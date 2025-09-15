# Base image with PowerShell
FROM mcr.microsoft.com/powershell:7.4-ubuntu-22.04

# Install Node.js + npm
RUN apt-get update && apt-get install -y curl gnupg \
    && curl -fsSL https://deb.nodesource.com/setup_20.x | bash - \
    && apt-get install -y nodejs git \
    && apt-get clean

WORKDIR /app

# Copy package.json & install deps
COPY package*.json ./
RUN npm install

# Copy your MCP server + scripts
COPY . .

# Expose the port your server listens on (e.g., 3000)
EXPOSE 8080

# Start your MCP server
CMD ["node", "server.js"]
