# Start from Node.js LTS image
FROM node:18-bullseye

# Install PowerShell Core
RUN apt-get update && apt-get install -y wget apt-transport-https software-properties-common \
    && wget -q "https://packages.microsoft.com/config/debian/11/packages-microsoft-prod.deb" \
    && dpkg -i packages-microsoft-prod.deb \
    && apt-get update \
    && apt-get install -y powershell \
    && rm -rf /var/lib/apt/lists/*

# Set working directory
WORKDIR /usr/src/app

# Copy package.json first (for caching npm install)
COPY package*.json ./

# Install Node.js dependencies
RUN npm install --omit=dev

# Copy the rest of the application
COPY . .

# Expose the port your server listens on
EXPOSE 8080

# Start the MCP server
CMD ["node", "server.js"]