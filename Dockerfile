FROM node:18-bullseye

# Install PowerShell + certificates
RUN apt-get update && apt-get install -y \
    wget \
    apt-transport-https \
    software-properties-common \
    ca-certificates \
    && wget -q "https://packages.microsoft.com/config/debian/11/packages-microsoft-prod.deb" \
    && dpkg -i packages-microsoft-prod.deb \
    && apt-get update \
    && apt-get install -y powershell \
    && update-ca-certificates \
    && rm -rf /var/lib/apt/lists/*


WORKDIR /usr/src/app

# Copy package.json first (for caching)
COPY package*.json ./

# Install dependencies (ESM-ready)
RUN npm install --omit=dev

# Copy rest of the project (server.js + scripts folder)
COPY . .

# Ensure shell script is executable
RUN chmod +x scripts/*.sh


EXPOSE 8080
ENV PORT=8080

CMD ["node", "server.js"]
