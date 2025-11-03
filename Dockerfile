# Use Node.js 20 as base image
FROM node:20

# Set working directory
WORKDIR /usr/src/app

# Copy package files
COPY package*.json ./

# Install dependencies
RUN npm install --production

# Copy application files
COPY server.js .

# Expose port 3000
EXPOSE 3000

# Set environment variable to indicate Docker environment
ENV CONTAINER_TYPE=docker

# Start the application
CMD ["npm", "start"]

