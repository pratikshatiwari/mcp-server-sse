FROM node:18-alpine

# Install required packages: bash, git, curl, PowerShell
RUN apk add --no-cache bash git curl wget \
    && wget https://github.com/PowerShell/PowerShell/releases/download/v7.4.5/powershell-7.4.5-linux-alpine-x64.tar.gz \
    && mkdir -p /opt/microsoft/powershell/7 \
    && tar zxf powershell-7.4.5-linux-alpine-x64.tar.gz -C /opt/microsoft/powershell/7 \
    && rm powershell-7.4.5-linux-alpine-x64.tar.gz \
    && ln -s /opt/microsoft/powershell/7/pwsh /usr/bin/pwsh

WORKDIR /app
COPY package*.json ./
RUN npm install --production
COPY . .

EXPOSE 8080

CMD ["node", "server.js"]

