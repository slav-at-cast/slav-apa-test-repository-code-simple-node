#!/bin/bash

# Script to test GKE Artifact Registry access using service account credentials
# Usage: ./test-registry-access.sh
#
# NOTE: This script uses --impersonate-service-account to test permissions
# without changing your active gcloud account.

set -e  # Exit on error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SERVICE_ACCOUNT_KEY="_keys/castai-gke-d49f6dd8.json"
PROJECT_ID="engineering-test-353509"
REGISTRY_LOCATIONS=("europe-north1" "us-central1" "europe-west1" "asia-east1")
REPOSITORY="apa-test-docker-fixer"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Testing GKE Artifact Registry Access${NC}"
echo -e "${GREEN}========================================${NC}"

# Check if service account key file exists
if [ ! -f "$SERVICE_ACCOUNT_KEY" ]; then
    echo -e "${RED}Error: Service account key file '$SERVICE_ACCOUNT_KEY' not found${NC}"
    exit 1
fi

# Extract service account email from the key file
SERVICE_ACCOUNT_EMAIL=$(cat "$SERVICE_ACCOUNT_KEY" | grep -o '"client_email": "[^"]*' | cut -d'"' -f4)

# Step 1: Show current active account (won't be changed)
echo -e "\n${YELLOW}Step 1: Current active account...${NC}"
CURRENT_ACCOUNT=$(gcloud config get-value account 2>/dev/null)
echo -e "${BLUE}Active account: $CURRENT_ACCOUNT${NC}"
echo -e "${BLUE}Testing with service account: $SERVICE_ACCOUNT_EMAIL${NC}"
echo -e "${GREEN}✓ Your active account will NOT be changed${NC}"

# Step 2: Set the project (this is safe and doesn't change auth)
echo -e "\n${YELLOW}Step 2: Ensuring project is set to $PROJECT_ID...${NC}"
gcloud config set project "$PROJECT_ID"
echo -e "${GREEN}✓ Project set${NC}"

# Step 3: List all Artifact Registry repositories
echo -e "\n${YELLOW}Step 3: Listing all Artifact Registry repositories...${NC}"
echo -e "${BLUE}Searching across common locations...${NC}\n"

for location in "${REGISTRY_LOCATIONS[@]}"; do
    echo -e "${BLUE}Checking location: $location${NC}"
    gcloud artifacts repositories list --location="$location" --impersonate-service-account="$SERVICE_ACCOUNT_EMAIL" 2>/dev/null || echo -e "${YELLOW}  No repositories found or no access in $location${NC}"
    echo ""
done

# Step 4: List all repositories in the project (all locations)
echo -e "\n${YELLOW}Step 4: Listing ALL repositories in project...${NC}"
gcloud artifacts repositories list --project="$PROJECT_ID" --impersonate-service-account="$SERVICE_ACCOUNT_EMAIL" 2>/dev/null || echo -e "${YELLOW}No repositories found or insufficient permissions${NC}"

# Step 5: Try to list images in the known repository
echo -e "\n${YELLOW}Step 5: Attempting to list images in known repository...${NC}"
for location in "${REGISTRY_LOCATIONS[@]}"; do
    echo -e "${BLUE}Checking $location-docker.pkg.dev/$PROJECT_ID/$REPOSITORY${NC}"
    
    # Try to list images
    IMAGES=$(gcloud artifacts docker images list "$location-docker.pkg.dev/$PROJECT_ID/$REPOSITORY" --impersonate-service-account="$SERVICE_ACCOUNT_EMAIL" 2>/dev/null || echo "")
    
    if [ -n "$IMAGES" ]; then
        echo -e "${GREEN}✓ Found images:${NC}"
        echo "$IMAGES"
        echo ""
        
        # Get detailed information about each image
        echo -e "${BLUE}Getting detailed image information...${NC}"
        gcloud artifacts docker images list "$location-docker.pkg.dev/$PROJECT_ID/$REPOSITORY" \
            --include-tags \
            --impersonate-service-account="$SERVICE_ACCOUNT_EMAIL" \
            --format="table(package,version,CREATE_TIME,UPDATE_TIME)" 2>/dev/null || true
        echo ""
    else
        echo -e "${YELLOW}  No images found or no access${NC}"
    fi
    echo ""
done

# Step 6: Test Docker authentication with service account key
echo -e "\n${YELLOW}Step 6: Testing Docker authentication with service account...${NC}"
echo -e "${BLUE}Using service account key for Docker authentication...${NC}"
# Use the service account key directly with docker login
cat "$SERVICE_ACCOUNT_KEY" | docker login -u _json_key --password-stdin https://europe-north1-docker.pkg.dev 2>/dev/null && \
    echo -e "${GREEN}✓ Docker authentication successful${NC}" || \
    echo -e "${YELLOW}⚠ Docker authentication failed${NC}"

# Step 7: Test pulling a specific image (if known)
echo -e "\n${YELLOW}Step 7: Testing image pull access...${NC}"
echo -e "${BLUE}Attempting to pull image metadata (not the full image)...${NC}"

# Try to inspect the known image
KNOWN_IMAGE="europe-north1-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/slav-apa-test-node:0.1"
echo -e "${BLUE}Testing access to: $KNOWN_IMAGE${NC}"

# Use docker manifest to test access without pulling
docker manifest inspect "$KNOWN_IMAGE" 2>/dev/null && echo -e "${GREEN}✓ Successfully accessed image manifest${NC}" || echo -e "${YELLOW}⚠ Could not access image manifest (may not exist or no permission)${NC}"

# Step 8: List all tags for images in the repository
echo -e "\n${YELLOW}Step 8: Listing all image tags...${NC}"
for location in "${REGISTRY_LOCATIONS[@]}"; do
    echo -e "${BLUE}Checking tags in $location...${NC}"
    gcloud artifacts docker tags list "$location-docker.pkg.dev/$PROJECT_ID/$REPOSITORY/slav-apa-test-node" --impersonate-service-account="$SERVICE_ACCOUNT_EMAIL" 2>/dev/null || echo -e "${YELLOW}  No tags found or no access${NC}"
    echo ""
done

# Step 9: Check IAM permissions
echo -e "\n${YELLOW}Step 9: Checking IAM permissions...${NC}"
echo -e "${BLUE}Service Account: $SERVICE_ACCOUNT_EMAIL${NC}"

echo -e "\n${BLUE}Checking project-level IAM policy...${NC}"
gcloud projects get-iam-policy "$PROJECT_ID" \
    --flatten="bindings[].members" \
    --filter="bindings.members:serviceAccount:$SERVICE_ACCOUNT_EMAIL" \
    --format="table(bindings.role)" 2>/dev/null || echo -e "${YELLOW}Could not retrieve IAM policy${NC}"

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}Test Complete!${NC}"
echo -e "${GREEN}========================================${NC}"

# Verify active account wasn't changed
echo -e "\n${YELLOW}Verifying active account...${NC}"
FINAL_ACCOUNT=$(gcloud config get-value account 2>/dev/null)
if [ "$CURRENT_ACCOUNT" = "$FINAL_ACCOUNT" ]; then
    echo -e "${GREEN}✓ Active account unchanged: $FINAL_ACCOUNT${NC}"
else
    echo -e "${RED}⚠ WARNING: Active account changed from $CURRENT_ACCOUNT to $FINAL_ACCOUNT${NC}"
    echo -e "${YELLOW}To restore your original account, run:${NC}"
    echo -e "${BLUE}  gcloud config set account $CURRENT_ACCOUNT${NC}"
fi

