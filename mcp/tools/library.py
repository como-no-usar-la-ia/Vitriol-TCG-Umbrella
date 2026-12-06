"""Library tools for MCP server."""

from typing import Any

from mcp.client import BFFClient


async def list_library_items(
    game: str | None = None,
    condition: str | None = None,
    location_id: str | None = None,
    limit: int = 50,
    offset: int = 0,
) -> dict[str, Any]:
    """List items in the user's library.

    Args:
        game: Optional game filter (mtg, lairen)
        condition: Optional condition filter
        location_id: Optional location filter
        limit: Maximum number of results (default: 50)
        offset: Pagination offset (default: 0)

    Returns:
        List of library items with card details
    """
    async with BFFClient() as client:
        params = {"limit": limit, "offset": offset}
        if game:
            params["game"] = game
        if condition:
            params["condition"] = condition
        if location_id:
            params["location_id"] = location_id

        result = await client.get("/api/v1/library/items", params=params)
        return result


async def add_to_library(
    catalog_card_id: str,
    quantity: int = 1,
    condition: str = "near_mint",
    is_foil: bool = False,
    location_id: str | None = None,
    notes: str | None = None,
) -> dict[str, Any]:
    """Add a card to the user's library.

    Args:
        catalog_card_id: UUID of the card from catalog
        quantity: Number of copies (default: 1)
        condition: Card condition (default: near_mint)
        is_foil: Whether the card is foil (default: false)
        location_id: Optional location UUID
        notes: Optional personal notes

    Returns:
        Created library item with details
    """
    async with BFFClient() as client:
        payload = {
            "catalog_card_id": catalog_card_id,
            "quantity": quantity,
            "condition": condition,
            "is_foil": is_foil,
        }
        if location_id:
            payload["location_id"] = location_id
        if notes:
            payload["notes"] = notes

        result = await client.post("/api/v1/library/items", json=payload)
        return result


async def update_library_item(
    item_id: str,
    quantity: int | None = None,
    condition: str | None = None,
    location_id: str | None = None,
    notes: str | None = None,
) -> dict[str, Any]:
    """Update an existing library item.

    Args:
        item_id: UUID of the library item
        quantity: New quantity
        condition: New condition
        location_id: New location UUID
        notes: New notes

    Returns:
        Updated library item
    """
    async with BFFClient() as client:
        payload = {}
        if quantity is not None:
            payload["quantity"] = quantity
        if condition is not None:
            payload["condition"] = condition
        if location_id is not None:
            payload["location_id"] = location_id
        if notes is not None:
            payload["notes"] = notes

        result = await client.patch(f"/api/v1/library/items/{item_id}", json=payload)
        return result


async def delete_library_item(item_id: str) -> dict[str, Any]:
    """Delete a library item.

    Args:
        item_id: UUID of the library item to delete

    Returns:
        Confirmation message
    """
    async with BFFClient() as client:
        result = await client.delete(f"/api/v1/library/items/{item_id}")
        return result


def get_library_tools() -> list[dict]:
    """Get library tool definitions for MCP."""
    return [
        {
            "name": "list_library_items",
            "description": "List items in the user's card library/collection",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "game": {
                        "type": "string",
                        "description": "Optional game filter",
                        "enum": ["mtg", "lairen"],
                    },
                    "condition": {
                        "type": "string",
                        "description": "Optional condition filter",
                        "enum": ["mint", "near_mint", "excellent", "good", "light_played", "played", "poor"],
                    },
                    "location_id": {
                        "type": "string",
                        "description": "Optional location UUID filter",
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Maximum results",
                        "default": 50,
                    },
                    "offset": {
                        "type": "integer",
                        "description": "Pagination offset",
                        "default": 0,
                    },
                },
            },
        },
        {
            "name": "add_to_library",
            "description": "Add a card to the user's library/collection",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "catalog_card_id": {
                        "type": "string",
                        "description": "UUID of card from catalog",
                    },
                    "quantity": {
                        "type": "integer",
                        "description": "Number of copies",
                        "default": 1,
                    },
                    "condition": {
                        "type": "string",
                        "description": "Card condition",
                        "enum": ["mint", "near_mint", "excellent", "good", "light_played", "played", "poor"],
                        "default": "near_mint",
                    },
                    "is_foil": {
                        "type": "boolean",
                        "description": "Is the card foil?",
                        "default": False,
                    },
                    "location_id": {
                        "type": "string",
                        "description": "Optional location UUID",
                    },
                    "notes": {
                        "type": "string",
                        "description": "Optional personal notes",
                    },
                },
                "required": ["catalog_card_id"],
            },
        },
        {
            "name": "update_library_item",
            "description": "Update an existing library item",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "item_id": {
                        "type": "string",
                        "description": "UUID of library item",
                    },
                    "quantity": {
                        "type": "integer",
                        "description": "New quantity",
                    },
                    "condition": {
                        "type": "string",
                        "description": "New condition",
                        "enum": ["mint", "near_mint", "excellent", "good", "light_played", "played", "poor"],
                    },
                    "location_id": {
                        "type": "string",
                        "description": "New location UUID",
                    },
                    "notes": {
                        "type": "string",
                        "description": "New notes",
                    },
                },
                "required": ["item_id"],
            },
        },
        {
            "name": "delete_library_item",
            "description": "Delete a library item from the collection",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "item_id": {
                        "type": "string",
                        "description": "UUID of library item to delete",
                    },
                },
                "required": ["item_id"],
            },
        },
    ]
