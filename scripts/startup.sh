#!/usr/bin/env bash
set -e

echo "Installing git..."
apt-get update && apt-get install -y git

echo "Starting MCP server..."
node server.js
