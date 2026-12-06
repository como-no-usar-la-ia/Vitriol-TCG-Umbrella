"""Configuration for MCP BFF Server."""

import os
from pydantic_settings import BaseSettings


class MCPSettings(BaseSettings):
    """MCP Server settings."""

    # BFF API
    bff_base_url: str = os.getenv("MCP_BFF_BASE_URL", "http://localhost:8000")
    bff_username: str = os.getenv("MCP_BFF_USERNAME", "demo2@example.com")
    bff_password: str = os.getenv("MCP_BFF_PASSWORD", "__REDACTADO_MCP_BFF_PASSWORD__")
    bff_tenant_id: str = os.getenv("MCP_BFF_TENANT_ID", "default")

    # Timeouts
    request_timeout: int = 30
    token_refresh_margin: int = 60  # Refresh token 60s before expiry

    class Config:
        env_prefix = "MCP_"


_settings = None


def get_settings() -> MCPSettings:
    """Get cached settings instance."""
    global _settings
    if _settings is None:
        _settings = MCPSettings()
    return _settings
