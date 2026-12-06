"""Location tools for MCP server."""

from typing import Any

from mcp.client import BFFClient


async def list_locations(type_filter: str | None = None) -> dict[str, Any]:
    """List all storage locations/containers.

    Args:
        type_filter: Optional type filter (box, binder, deck, other)

    Returns:
        List of locations with details
    """
    async with BFFClient() as client:
        params = {}
        if type_filter:
            params["type"] = type_filter

        result = await client.get("/api/v1/library/locations", params=params)
        return result


async def create_location(
    name: str,
    location_type: str,
    description: str | None = None,
) -> dict[str, Any]:
    """Create a new storage location/container.

    Args:
        name: Name of the location
        location_type: Type (box, binder, deck, other)
        description: Optional description

    Returns:
        Created location with UUID
    """
    async with BFFClient() as client:
        payload = {
            "name": name,
            "type": location_type,
        }
        if description:
            payload["description"] = description

        result = await client.post("/api/v1/library/locations", json=payload)
        return result


async def update_location(
    location_id: str,
    name: str | None = None,
    description: str | None = None,
) -> dict[str, Any]:
    """Update an existing location.

    Args:
        location_id: UUID of the location
        name: New name
        description: New description

    Returns:
        Updated location
    """
    async with BFFClient() as client:
        payload = {}
        if name is not None:
            payload["name"] = name
        if description is not None:
            payload["description"] = description

        result = await client.patch(
            f"/api/v1/library/locations/{location_id}",
            json=payload,
        )
        return result


async def delete_location(location_id: str) -> dict[str, Any]:
    """Delete a location.

    Args:
        location_id: UUID of the location to delete

    Returns:
        Confirmation message
    """
    async with BFFClient() as client:
        result = await client.delete(f"/api/v1/library/locations/{location_id}")
        return result


def get_location_tools() -> list[dict]:
    """Get location tool definitions for MCP."""
    return [
        {
            "name": "list_locations",
            "description": "List all storage locations/containers (boxes, binders, decks)",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "type_filter": {
                        "type": "string",
                        "description": "Optional type filter",
                        "enum": ["box", "binder", "deck", "other"],
                    },
                },
            },
        },
        {
            "name": "create_location",
            "description": "Create a new storage location/container",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "name": {
                        "type": "string",
                        "description": "Name of the location",
                    },
                    "location_type": {
                        "type": "string",
                        "description": "Type of location",
                        "enum": ["box", "binder", "deck", "other"],
                    },
                    "description": {
                        "type": "string",
                        "description": "Optional description",
                    },
                },
                "required": ["name", "location_type"],
            },
        },
        {
            "name": "update_location",
            "description": "Update an existing location",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "location_id": {
                        "type": "string",
                        "description": "UUID of location",
                    },
                    "name": {
                        "type": "string",
                        "description": "New name",
                    },
                    "description": {
                        "type": "string",
                        "description": "New description",
                    },
                },
                "required": ["location_id"],
            },
        },
        {
            "name": "delete_location",
            "description": "Delete a storage location",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "location_id": {
                        "type": "string",
                        "description": "UUID of location to delete",
                    },
                },
                "required": ["location_id"],
            },
        },
    ]
