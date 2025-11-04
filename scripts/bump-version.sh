#!/bin/bash

# Script to bump the application version
# Usage: ./bump-version.sh <new_version>
# Example: ./bump-version.sh 0.12

set -e  # Exit on error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
REGISTRY="europe-north1-docker.pkg.dev"
PROJECT_ID="engineering-test-353509"
REPOSITORY="apa-test-docker-fixer"
IMAGE_NAME="slav-apa-test-node"
PLATFORM="linux/amd64"
DEPLOYMENT_FILE="k8s-deployment.yaml"
DOCKERFILE="Dockerfile"

# Check if version argument is provided
if [ -z "$1" ]; then
    echo -e "${RED}Error: Version number is required${NC}"
    echo "Usage: $0 <new_version>"
    echo "Example: $0 0.12"
    exit 1
fi

NEW_VERSION="$1"
FULL_IMAGE_NAME="${REGISTRY}/${PROJECT_ID}/${REPOSITORY}/${IMAGE_NAME}:${NEW_VERSION}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Bumping version to: ${NEW_VERSION}${NC}"
echo -e "${GREEN}========================================${NC}"

# Step 1: Update Dockerfile labels
echo -e "\n${YELLOW}Step 1: Updating Dockerfile annotations...${NC}"
sed -i.bak "s/LABEL org.opencontainers.image.version=\".*\"/LABEL org.opencontainers.image.version=\"${NEW_VERSION}\"/" "${DOCKERFILE}"
sed -i.bak "s/LABEL version=\".*\"/LABEL version=\"${NEW_VERSION}\"/" "${DOCKERFILE}"
rm "${DOCKERFILE}.bak"
echo -e "${GREEN}✓ Dockerfile updated${NC}"

# Step 2: Build Docker image for the correct platform
echo -e "\n${YELLOW}Step 2: Building Docker image for ${PLATFORM}...${NC}"
docker buildx build --platform "${PLATFORM}" -t "${FULL_IMAGE_NAME}" --push .
echo -e "${GREEN}✓ Image built and pushed: ${FULL_IMAGE_NAME}${NC}"

# Step 3: Update Kubernetes deployment YAML
echo -e "\n${YELLOW}Step 3: Updating Kubernetes deployment...${NC}"

# Update the image tag in the deployment file
sed -i.bak "s|image: ${REGISTRY}/${PROJECT_ID}/${REPOSITORY}/${IMAGE_NAME}:.*|image: ${FULL_IMAGE_NAME}|" "${DEPLOYMENT_FILE}"

# Update the annotation version
sed -i.bak "s/version: \".*\"/version: \"${NEW_VERSION}\"/" "${DEPLOYMENT_FILE}"

rm "${DEPLOYMENT_FILE}.bak"
echo -e "${GREEN}✓ Kubernetes deployment file updated${NC}"

# Step 4: Apply the changes to the cluster
echo -e "\n${YELLOW}Step 4: Applying changes to Kubernetes cluster...${NC}"
kubectl apply -f "${DEPLOYMENT_FILE}"
echo -e "${GREEN}✓ Deployment configuration applied${NC}"

# Step 5: Restart the deployment
echo -e "\n${YELLOW}Step 5: Restarting deployment...${NC}"
kubectl rollout restart deployment/${IMAGE_NAME}
echo -e "${GREEN}✓ Deployment restarted${NC}"

# Step 6: Wait for rollout to complete
echo -e "\n${YELLOW}Step 6: Waiting for rollout to complete...${NC}"
kubectl rollout status deployment/${IMAGE_NAME} --timeout=300s

# Step 7: Verify the deployment
echo -e "\n${YELLOW}Step 7: Verifying deployment...${NC}"
kubectl get pods -l app=${IMAGE_NAME}

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}✓ Successfully bumped to version ${NEW_VERSION}${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "\nImage: ${FULL_IMAGE_NAME}"
echo -e "\nTo verify the running version:"
echo -e "  kubectl describe pod -l app=${IMAGE_NAME} | grep Image:"

