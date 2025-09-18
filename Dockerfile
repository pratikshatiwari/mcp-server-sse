FROM node:18-alpine

# Install jq
RUN apt-get update && apt-get install -y jq dos2unix git \
    && rm -rf /var/lib/apt/lists/*
    
WORKDIR /app
COPY package*.json ./
RUN npm install --production
COPY . .

EXPOSE 8080
CMD ["node", "server.js"]