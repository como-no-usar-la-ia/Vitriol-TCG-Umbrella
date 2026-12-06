"""HTTP client for BFF API with JWT authentication."""

import asyncio
import logging
from datetime import datetime, timedelta
from typing import Any

import httpx

from mcp.config import get_settings

logger = logging.getLogger(__name__)


class BFFClient:
    """HTTP client for BFF API with automatic JWT authentication."""

    def __init__(self):
        self.settings = get_settings()
        self.client = httpx.AsyncClient(
            base_url=self.settings.bff_base_url,
            timeout=self.settings.request_timeout,
        )
        self.token: str | None = None
        self.token_expires_at: datetime | None = None
        self._auth_lock = asyncio.Lock()

    async def __aenter__(self):
        """Async context manager entry."""
        await self.authenticate()
        return self

    async def __aexit__(self, exc_type, exc_val, exc_tb):
        """Async context manager exit."""
        await self.close()

    async def close(self):
        """Close HTTP client."""
        await self.client.aclose()

    async def authenticate(self) -> None:
        """Authenticate with BFF and get JWT token."""
        async with self._auth_lock:
            logger.info("Authenticating with BFF...", extra={"username": self.settings.bff_username})

            response = await self.client.post(
                "/api/v1/auth/login",
                json={
                    "email": self.settings.bff_username,
                    "password": self.settings.bff_password,
                    "tenant_id": self.settings.bff_tenant_id,
                },
            )
            response.raise_for_status()

            data = response.json()
            self.token = data["access_token"]
            expires_in = data.get("expires_in", 3600)  # Default 1 hour
            self.token_expires_at = datetime.utcnow() + timedelta(seconds=expires_in)

            logger.info("Authentication successful", extra={
                "username": self.settings.bff_username,
                "expires_at": self.token_expires_at.isoformat(),
            })

    async def _ensure_authenticated(self) -> None:
        """Ensure we have a valid token, refresh if needed."""
        if self.token is None or self.token_expires_at is None:
            await self.authenticate()
            return

        # Refresh if token expires soon
        refresh_threshold = datetime.utcnow() + timedelta(
            seconds=self.settings.token_refresh_margin
        )
        if self.token_expires_at <= refresh_threshold:
            logger.info("Token expires soon, refreshing...")
            await self.authenticate()

    async def request(
        self,
        method: str,
        path: str,
        **kwargs: Any,
    ) -> dict[str, Any]:
        """Make authenticated request to BFF."""
        await self._ensure_authenticated()

        headers = kwargs.pop("headers", {})
        headers["Authorization"] = f"Bearer {self.token}"

        response = await self.client.request(
            method=method,
            url=path,
            headers=headers,
            **kwargs,
        )

        # Handle auth errors by re-authenticating once
        if response.status_code == 401:
            logger.warning("Got 401, re-authenticating...")
            await self.authenticate()
            headers["Authorization"] = f"Bearer {self.token}"
            response = await self.client.request(
                method=method,
                url=path,
                headers=headers,
                **kwargs,
            )

        response.raise_for_status()
        return response.json()

    async def get(self, path: str, **kwargs: Any) -> dict[str, Any]:
        """GET request."""
        return await self.request("GET", path, **kwargs)

    async def post(self, path: str, **kwargs: Any) -> dict[str, Any]:
        """POST request."""
        return await self.request("POST", path, **kwargs)

    async def put(self, path: str, **kwargs: Any) -> dict[str, Any]:
        """PUT request."""
        return await self.request("PUT", path, **kwargs)

    async def patch(self, path: str, **kwargs: Any) -> dict[str, Any]:
        """PATCH request."""
        return await self.request("PATCH", path, **kwargs)

    async def delete(self, path: str, **kwargs: Any) -> dict[str, Any]:
        """DELETE request."""
        return await self.request("DELETE", path, **kwargs)
