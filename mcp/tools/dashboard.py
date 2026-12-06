"""Dashboard tools for MCP server."""

from typing import Any

from mcp.client import BFFClient


async def get_dashboard_stats() -> dict[str, Any]:
    """Get dashboard statistics for the user's collection.

    Returns:
        Statistics including total cards, unique cards, distribution by game/condition/rarity
    """
    async with BFFClient() as client:
        result = await client.get("/api/v1/library/dashboard")
        return result


def get_dashboard_tools() -> list[dict]:
    """Get dashboard tool definitions for MCP."""
    return [
        {
            "name": "get_dashboard_stats",
            "description": "Get statistics and overview of the user's card collection",
            "inputSchema": {
                "type": "object",
                "properties": {},
            },
        },
    ]
