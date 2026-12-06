#!/usr/bin/env python3
"""MCP Server for MTCG BFF API.

This server exposes BFF API operations as MCP tools that Claude can use.
"""

import asyncio
import json
import logging
import sys
from pathlib import Path
from typing import Any

# Add parent directory to path so we can import mcp module
sys.path.insert(0, str(Path(__file__).parent.parent))

from mcp.tools import get_all_tools
from mcp.tools.search import search_cards, get_card_details, list_sets, search_semantic
from mcp.tools.library import (
    list_library_items,
    add_to_library,
    update_library_item,
    delete_library_item,
)
from mcp.tools.locations import (
    list_locations,
    create_location,
    update_location,
    delete_location,
)
from mcp.tools.dashboard import get_dashboard_stats

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format="[%(asctime)s] %(levelname)s: %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
logger = logging.getLogger(__name__)


# Map tool names to functions
TOOL_FUNCTIONS = {
    # Search
    "search_cards": search_cards,
    "get_card_details": get_card_details,
    "list_sets": list_sets,
    "search_semantic": search_semantic,
    # Library
    "list_library_items": list_library_items,
    "add_to_library": add_to_library,
    "update_library_item": update_library_item,
    "delete_library_item": delete_library_item,
    # Locations
    "list_locations": list_locations,
    "create_location": create_location,
    "update_location": update_location,
    "delete_location": delete_location,
    # Dashboard
    "get_dashboard_stats": get_dashboard_stats,
}


class MCPServer:
    """MCP Server implementation."""

    def __init__(self):
        self.tools = get_all_tools()
        logger.info("MCP Server initialized", extra={"tool_count": len(self.tools)})

    async def handle_initialize(self, params: dict) -> dict:
        """Handle initialize request."""
        logger.info("Client initialized", extra={"protocol_version": params.get("protocolVersion")})
        return {
            "protocolVersion": "0.1.0",
            "serverInfo": {
                "name": "mtcg-bff",
                "version": "0.1.0",
            },
            "capabilities": {
                "tools": {},
            },
        }

    async def handle_list_tools(self, params: dict) -> dict:
        """Handle tools/list request."""
        logger.info("Listing tools", extra={"count": len(self.tools)})
        return {"tools": self.tools}

    async def handle_call_tool(self, params: dict) -> dict:
        """Handle tools/call request."""
        tool_name = params.get("name")
        arguments = params.get("arguments", {})

        logger.info("Tool called", extra={"tool": tool_name, "arguments": str(arguments)})

        if tool_name not in TOOL_FUNCTIONS:
            error_msg = f"Unknown tool: {tool_name}"
            logger.error(error_msg)
            return {
                "isError": True,
                "content": [
                    {
                        "type": "text",
                        "text": error_msg,
                    }
                ],
            }

        try:
            func = TOOL_FUNCTIONS[tool_name]
            result = await func(**arguments)

            logger.info("Tool completed", extra={"tool": tool_name})

            return {
                "content": [
                    {
                        "type": "text",
                        "text": json.dumps(result, indent=2),
                    }
                ],
            }

        except Exception as e:
            error_msg = f"Tool execution error: {str(e)}"
            logger.error(error_msg, extra={"tool": tool_name}, exc_info=True)
            return {
                "isError": True,
                "content": [
                    {
                        "type": "text",
                        "text": error_msg,
                    }
                ],
            }

    async def handle_request(self, request: dict) -> dict:
        """Handle incoming MCP request."""
        method = request.get("method")

        if method == "initialize":
            return await self.handle_initialize(request.get("params", {}))
        elif method == "tools/list":
            return await self.handle_list_tools(request.get("params", {}))
        elif method == "tools/call":
            return await self.handle_call_tool(request.get("params", {}))
        else:
            return {
                "error": {
                    "code": -32601,
                    "message": f"Method not found: {method}",
                }
            }

    async def run(self):
        """Run the MCP server (stdio transport)."""
        logger.info("MCP Server starting...")

        try:
            # Read requests from stdin, write responses to stdout
            loop = asyncio.get_event_loop()

            while True:
                # Read a line from stdin
                line = await loop.run_in_executor(None, sys.stdin.readline)
                if not line:
                    break

                line = line.strip()
                if not line:
                    continue

                try:
                    request = json.loads(line)
                    response = await self.handle_request(request)

                    # Add request ID if present
                    if "id" in request:
                        response["id"] = request["id"]

                    # Write response to stdout
                    sys.stdout.write(json.dumps(response) + "\n")
                    sys.stdout.flush()

                except json.JSONDecodeError as e:
                    logger.error("Invalid JSON request", exc_info=True)
                    error_response = {
                        "error": {
                            "code": -32700,
                            "message": f"Parse error: {str(e)}",
                        }
                    }
                    sys.stdout.write(json.dumps(error_response) + "\n")
                    sys.stdout.flush()

        except KeyboardInterrupt:
            logger.info("Server interrupted by user")
        except Exception as e:
            logger.error("Server error", exc_info=True)
            raise
        finally:
            logger.info("MCP Server shutting down...")


async def main():
    """Main entry point."""
    server = MCPServer()
    await server.run()


if __name__ == "__main__":
    asyncio.run(main())
