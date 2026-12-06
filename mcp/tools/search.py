"""Search tools for MCP server."""

from typing import Any

from mcp.client import BFFClient


async def search_cards(
    query: str,
    game: str | None = None,
    limit: int = 20,
) -> dict[str, Any]:
    """Search for cards by text query.

    Args:
        query: Text to search for in card names/text
        game: Optional game filter (mtg, lairen)
        limit: Maximum number of results (default: 20)

    Returns:
        List of matching cards with details
    """
    async with BFFClient() as client:
        params = {"q": query, "limit": limit}
        if game:
            params["game"] = game

        result = await client.get("/api/v1/search/cards", params=params)
        return result


async def get_card_details(card_id: str) -> dict[str, Any]:
    """Get detailed information about a specific card.

    Args:
        card_id: UUID of the card

    Returns:
        Card details including all metadata
    """
    async with BFFClient() as client:
        result = await client.get(f"/api/v1/catalog/items/{card_id}")
        return result


async def list_sets(game: str | None = None) -> dict[str, Any]:
    """List all available card sets.

    Args:
        game: Optional game filter (mtg, lairen)

    Returns:
        List of sets with codes and names
    """
    async with BFFClient() as client:
        params = {}
        if game:
            params["game"] = game

        result = await client.get("/api/v1/search/sets", params=params)
        return result


async def search_semantic(
    query: str,
    game: str | None = None,
    limit: int = 10,
) -> dict[str, Any]:
    """Semantic search for cards by natural language description.

    Args:
        query: Natural language description of what you're looking for
        game: Optional game filter (mtg, lairen)
        limit: Maximum number of results (default: 10)

    Returns:
        List of semantically similar cards
    """
    async with BFFClient() as client:
        params = {"q": query, "limit": limit}
        if game:
            params["game"] = game

        result = await client.get("/api/v1/search/semantic", params=params)
        return result


def get_search_tools() -> list[dict]:
    """Get search tool definitions for MCP."""
    return [
        {
            "name": "search_cards",
            "description": "Search for cards by text query (full-text search)",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "Text to search for in card names/text",
                    },
                    "game": {
                        "type": "string",
                        "description": "Optional game filter (mtg, lairen)",
                        "enum": ["mtg", "lairen"],
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Maximum number of results",
                        "default": 20,
                    },
                },
                "required": ["query"],
            },
        },
        {
            "name": "get_card_details",
            "description": "Get detailed information about a specific card",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "card_id": {
                        "type": "string",
                        "description": "UUID of the card",
                    },
                },
                "required": ["card_id"],
            },
        },
        {
            "name": "list_sets",
            "description": "List all available card sets",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "game": {
                        "type": "string",
                        "description": "Optional game filter (mtg, lairen)",
                        "enum": ["mtg", "lairen"],
                    },
                },
            },
        },
        {
            "name": "search_semantic",
            "description": "Semantic search for cards by natural language description",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "Natural language description",
                    },
                    "game": {
                        "type": "string",
                        "description": "Optional game filter (mtg, lairen)",
                        "enum": ["mtg", "lairen"],
                    },
                    "limit": {
                        "type": "integer",
                        "description": "Maximum number of results",
                        "default": 10,
                    },
                },
                "required": ["query"],
            },
        },
    ]
