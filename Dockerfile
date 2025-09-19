FROM node:20-bullseye

# Install PowerShell Core (pwsh)
# Install PowerShell Core (pwsh) + jq
FROM node:20-bullseye

# Install git, ca-certificates, and powershell
RUN apt-get update && \
    apt-get install -y wget apt-transport-https software-properties-common jq ca-certificates git && \
    update-ca-certificates && \
    wget -q https://packages.microsoft.com/config/debian/11/packages-microsoft-prod.deb && \
    dpkg -i packages-microsoft-prod.deb && \
    apt-get update && \
    apt-get install -y powershell git && \
    git config --global http.sslVerify true

# Force PowerShell to use system certs
ENV DOTNET_SYSTEM_NET_HTTP_USESOCKETSHTTPHANDLER=0

# Create app directory
WORKDIR /usr/src/app

# Copy package.json first and install dependencies
COPY package*.json ./
RUN npm install --omit=dev

# Copy rest of the app
COPY . .

# Ensure shell scripts are executable
RUN chmod +x ./scripts/*.sh

# Convert scripts to LF line endings
RUN find ./scripts -type f -name "*.sh" -exec dos2unix {} \;

# Optional: configure git globally
#RUN git config --global http.sslVerify false   # (only for debugging)

# Expose MCP server port
EXPOSE 8080

# Start Node.js MCP server
CMD ["node", "server.js"]
