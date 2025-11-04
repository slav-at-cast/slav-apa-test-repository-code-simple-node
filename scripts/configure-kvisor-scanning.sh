#!/bin/bash

# Configuration variables
CLUSTER_NAME="sstankov-manual-03-11-standard"
REGION="europe-central2"
PROJECT_ID="engineering-test-353509"
REGISTRY="europe-north1-docker.pkg.dev"
REPOSITORY="apa-test-docker-fixer"

echo "=== Configuring Kvisor for Private Image Scanning ==="

# 1. Get cluster credentials (if not already configured)
echo "Step 1: Ensuring cluster credentials are configured..."
gcloud container clusters get-credentials $CLUSTER_NAME \
  --region $REGION \
  --project $PROJECT_ID

# 2. Verify Kvisor is installed
echo ""
echo "Step 2: Checking Kvisor installation..."
kubectl get deployment castai-kvisor-controller -n castai-agent

# 3. Create image pull secret for Artifact Registry (optional but recommended for explicit access)
echo ""
echo "Step 3: Creating image pull secret for Artifact Registry..."
kubectl create secret docker-registry artifact-registry-kvisor-secret \
  -n castai-agent \
  --docker-server=$REGISTRY \
  --docker-username=_json_key \
  --docker-password="$(cat _keys/engineering-test-353509-221c4f35bb75.json)" \
  --docker-email=user@example.com \
  --dry-run=client -o yaml | kubectl apply -f -

# 4. Configure Kvisor to use the image pull secret
echo ""
echo "Step 4: Configuring Kvisor to use the image pull secret..."
helm repo add castai-helm https://castai.github.io/helm-charts 2>/dev/null || true
helm repo update castai-helm
helm upgrade castai-kvisor castai-helm/castai-kvisor \
  -n castai-agent \
  --reuse-values \
  --set controller.extraArgs.image-private-registry-pull-secret=artifact-registry-kvisor-secret

# 5. Verify the configuration
echo ""
echo "Step 5: Verifying Kvisor configuration..."
kubectl get pods -n castai-agent -l app.kubernetes.io/name=castai-kvisor-controller

# 6. Check Kvisor logs for any authentication issues
echo ""
echo "Step 6: Checking Kvisor logs..."
sleep 5
kubectl logs -l app.kubernetes.io/name=castai-kvisor-controller -n castai-agent --tail=50 | grep -i "authentication\|auth\|registry" || echo "✅ No authentication errors found"

echo ""
echo "=== Configuration Complete ==="
echo "Kvisor is now configured to scan images from:"
echo "  Registry: $REGISTRY"
echo "  Repository: $REPOSITORY"
echo ""
echo "Your deployed image:"
kubectl get pods -n default -l app=slav-apa-test-node -o jsonpath='{.items[0].spec.containers[0].image}'
echo ""
echo ""
echo "To verify scanning is working, check the CAST AI console:"
echo "  -> Security -> Vulnerabilities"
echo ""
echo "To view real-time logs:"
echo "  kubectl logs -f -l app.kubernetes.io/name=castai-kvisor-controller -n castai-agent"

