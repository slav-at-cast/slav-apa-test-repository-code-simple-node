# Complete Deployment Steps for GKE + CAST AI + Private Image Scanning

## Prerequisites
- GCP Project: `engineering-test-353509`
- CAST AI Organization ID: `78629bb8-0f1d-402c-aeaa-3b952a267e18`
- Service Account Key: `_keys/engineering-test-353509-221c4f35bb75.json`
- Artifact Registry: `europe-north1-docker.pkg.dev/engineering-test-353509/apa-test-docker-fixer`

---

## Step 1: Create GKE Cluster

```bash
gcloud container clusters create sstankov-manual-04-11-standard \
  --region europe-central2 \
  --project engineering-test-353509 \
  --num-nodes 1 \
  --machine-type n1-standard-2
```

---

## Step 2: Connect to Cluster

```bash
gcloud container clusters get-credentials sstankov-manual-04-11-standard \
  --region europe-central2 \
  --project engineering-test-353509
```

---

## Step 3: Install CAST AI Agents

### 3.1: Go to CAST AI Console
Visit: https://console.cast.ai/dashboard?org=78629bb8-0f1d-402c-aeaa-3b952a267e18

### 3.2: Run the onboarding scripts for GKE, something like:

```
helm repo add castai-helm https://castai.github.io/helm-charts && \
helm repo update castai-helm && \
helm upgrade --install castware-operator \
	--namespace castai-agent --create-namespace \
	--set apiKeySecret.apiKey="xxxx" \
	--set defaultCluster.provider="gke" \
	--set defaultCluster.api.apiUrl="https://api.cast.ai" \
	--set defaultComponents.enabled=true \
	--version "0.0.23" \
	--atomic --wait \
	castai-helm/castware-operator
```

Run step 2 afterwards. 
You should see:

```
✓ Finished testing castai-workload-autoscaler.
Scaling castai-agent:
deployment.apps/castai-agent scaled
```

Cluster should be visible in main dashboard.

---

## Step 4: Enable APA Integration

Go to: https://console.cast.ai/apa/integrations/clusters?org=78629bb8-0f1d-402c-aeaa-3b952a267e18

Click to Enable APA, scrupt should be something like:

```
/bin/bash -c "$(curl -H 'Authorization: Token xxxx' -fsSL 'https://api.cast.ai/application-automation/v1alpha/organizations/78629bb8-0f1d-402c-aeaa-3b952a267e18/clusters/034f0519-ba62-456a-b858-6012fdfed08c/apa-agents:getInstallScript')"
```

---

Validation STEP validate cast-ai agents are running.

```
kubectl get pods -n castai-agent
```

Validate that that runbook operator is good

```
kubectl describe pods castai-apa-runbook-operator-6f4c85bf57-c2cd7 -n=castai-agent
```

Strart traling the pod:

```
kubectl logs -f castai-apa-runbook-operator-6f4c85bf57-c2cd7 -n castai-agent
```


--- SKIP, after config 

## Step 5: Build and Push Docker Image

### 5.1: Configure Docker for Artifact Registry
```bash
gcloud auth configure-docker europe-north1-docker.pkg.dev
```

### 5.2: Build for AMD64 (GKE nodes)
```bash
docker buildx build --platform linux/amd64 \
  -t europe-north1-docker.pkg.dev/engineering-test-353509/apa-test-docker-fixer/slav-apa-test-node:0.1 \
  --push .
```

--- SKIP, after config

## Step 6: Grant Artifact Registry Permissions

```bash
# Grant permission to CAST AI service account
gcloud projects add-iam-policy-binding engineering-test-353509 \
  --member=serviceAccount:castai-gke-d49f6dd8@engineering-test-353509.iam.gserviceaccount.com \
  --role=roles/artifactregistry.reader \
  --condition=None

# Grant permission to default compute service account
gcloud projects add-iam-policy-binding engineering-test-353509 \
  --member=serviceAccount:1092480157775-compute@developer.gserviceaccount.com \
  --role=roles/artifactregistry.reader \
  --condition=None
```

---

## Step 7: Deploy Application to Kubernetes

### 7.1: Create image pull secret
```bash
kubectl create secret docker-registry artifact-registry-secret \
  --docker-server=europe-north1-docker.pkg.dev \
  --docker-username=_json_key \
  --docker-password="$(cat _keys/engineering-test-353509-221c4f35bb75.json)" \
  --docker-email=user@example.com
```

### 7.2: Deploy the application
```bash
kubectl apply -f k8s-deployment.yaml
```

### 7.3: Check deployment status
```bash
kubectl get pods,services -l app=slav-apa-test-node
```

### 7.4: Test the application
```bash
# Get the external IP
kubectl get service slav-apa-test-node -o jsonpath='{.status.loadBalancer.ingress[0].ip}'

# Test the endpoint
curl http://<EXTERNAL_IP>/
```


---

## Step 8: Configure Private Image Scanning

Now image should be visible in Kvisor:

https://console.cast.ai/organization/security/vulnerability-management/image-security?org=78629bb8-0f1d-402c-aeaa-3b952a267e18&org-security-vulnerability-management_freeText=slav

However continue, if not, or permission issues.


### 8.1: Run the Kvisor configuration script
```bash
cd /Users/sstankov/git/slav-apa-test-repository-code-simple-node && \
chmod +x scripts/configure-kvisor-scanning.sh && \
./scripts/configure-kvisor-scanning.sh
```

### 8.2: Restart Kvisor to force reconciliation
```bash
kubectl rollout restart -n castai-agent deploy/castai-kvisor-controller
```

### 8.3: Monitor Kvisor logs
```bash
kubectl logs -f -n castai-agent -l app.kubernetes.io/name=castai-kvisor-controller
```

---

## Step 9: Verify Everything is Working

### 9.1: Check all CAST AI components
```bash
kubectl get pods -n castai-agent
```

### 9.2: Check your application
```bash
kubectl get pods -l app=slav-apa-test-node
```

### 9.3: Check CAST AI Console
- **Dashboard**: https://console.cast.ai/dashboard?org=78629bb8-0f1d-402c-aeaa-3b952a267e18
- **Security → Vulnerabilities**: Check for image scan results
- **APA**: https://console.cast.ai/apa/integrations/clusters?org=78629bb8-0f1d-402c-aeaa-3b952a267e18

---

 Configure APA runbook....


---


---



## Quick Commands Reference

### Deployment
```bash
# Build and push image
docker buildx build --platform linux/amd64 \
  -t europe-north1-docker.pkg.dev/engineering-test-353509/apa-test-docker-fixer/slav-apa-test-node:0.1 \
  --push .

# Deploy to Kubernetes
kubectl apply -f k8s-deployment.yaml

# Check status
kubectl get pods,svc -l app=slav-apa-test-node
```

### Image Scanning
```bash
# Configure Kvisor
./scripts/configure-kvisor-scanning.sh

# Restart Kvisor
kubectl rollout restart -n castai-agent deploy/castai-kvisor-controller

# Monitor logs
kubectl logs -f -n castai-agent -l app.kubernetes.io/name=castai-kvisor-controller
```

### Troubleshooting
```bash
# Check pod details
kubectl describe pod -l app=slav-apa-test-node

# Check Kvisor status
kubectl get pods -n castai-agent -l app.kubernetes.io/name=castai-kvisor-controller

# Check image pull secret
kubectl get secret artifact-registry-secret -o yaml

# Check service external IP
kubectl get svc slav-apa-test-node
```

---

## Important Notes

1. **Platform Architecture**: Always build Docker images with `--platform linux/amd64` for GKE
2. **Image Pull Secrets**: Both the application and Kvisor need access to private registries
3. **IAM Permissions**: Both CAST AI service account and compute service account need `artifactregistry.reader` role
4. **Kvisor Scanning**: After configuration changes, restart Kvisor to force immediate reconciliation
5. **GKE + Artifact Registry**: According to CAST AI docs, no special configuration needed for GKE, but explicit secrets help ensure scanning works

---

## Next Time Quick Start

If you already have the cluster and CAST AI installed:

```bash
# 1. Connect to cluster
gcloud container clusters get-credentials sstankov-manual-04-11-standard \
  --region europe-central2 --project engineering-test-353509

# 2. Build and deploy
docker buildx build --platform linux/amd64 \
  -t europe-north1-docker.pkg.dev/engineering-test-353509/apa-test-docker-fixer/slav-apa-test-node:0.1 \
  --push .

kubectl apply -f k8s-deployment.yaml

# 3. Configure and restart Kvisor
./scripts/configure-kvisor-scanning.sh
kubectl rollout restart -n castai-agent deploy/castai-kvisor-controller

# 4. Verify
kubectl get pods -l app=slav-apa-test-node
curl http://$(kubectl get svc slav-apa-test-node -o jsonpath='{.status.loadBalancer.ingress[0].ip}')/
```

Done! 🎉

