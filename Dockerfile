# Use Node.js 20 base image
FROM node:20

# Install jq + other useful tools
RUN apt-get update && apt-get install -y \
    bash \
    jq \
    dos2unix \
    git \
 && rm -rf /var/lib/apt/lists/*

# Set working directory
WORKDIR /app

# Copy package.json and install dependencies
COPY package*.json ./
RUN npm install --production

# Copy app source
COPY . .

# Expose port (adjust if your app uses a different port)
EXPOSE 8080

# Start app
CMD ["npm", "start"]
