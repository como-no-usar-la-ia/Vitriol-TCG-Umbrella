"""MCP Tools for BFF API."""

from mcp.tools.search import get_search_tools
from mcp.tools.library import get_library_tools
from mcp.tools.locations import get_location_tools
from mcp.tools.dashboard import get_dashboard_tools


def get_all_tools():
    """Get all available tools."""
    return [
        *get_search_tools(),
        *get_library_tools(),
        *get_location_tools(),
        *get_dashboard_tools(),
    ]
