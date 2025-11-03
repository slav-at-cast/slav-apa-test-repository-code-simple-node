const express = require('express');
const os = require('os');
const fs = require('fs');

const app = express();
const PORT = 3000;
const START_TIME = new Date();

// Function to get Docker metadata
function getDockerMetadata() {
  const dockerInfo = {
    isDocker: false,
    containerInfo: {}
  };

  try {
    // Check if running in Docker by looking for .dockerenv file
    if (fs.existsSync('/.dockerenv')) {
      dockerInfo.isDocker = true;
    }

    // Try to read cgroup to confirm Docker
    if (fs.existsSync('/proc/self/cgroup')) {
      const cgroup = fs.readFileSync('/proc/self/cgroup', 'utf8');
      if (cgroup.includes('docker')) {
        dockerInfo.isDocker = true;
      }
    }

    // Get hostname (container ID in Docker)
    dockerInfo.containerInfo.hostname = os.hostname();

    // Get environment variables that might contain Docker info
    const dockerEnvVars = {};
    Object.keys(process.env).forEach(key => {
      if (key.startsWith('DOCKER_') || key.startsWith('CONTAINER_')) {
        dockerEnvVars[key] = process.env[key];
      }
    });
    
    if (Object.keys(dockerEnvVars).length > 0) {
      dockerInfo.containerInfo.environmentVariables = dockerEnvVars;
    }

    // Try to read Docker labels/annotations if available
    // Note: These are typically not directly accessible from inside the container
    // but we can check for common mounted paths
    if (fs.existsSync('/etc/hostname')) {
      dockerInfo.containerInfo.hostnameFile = fs.readFileSync('/etc/hostname', 'utf8').trim();
    }

  } catch (error) {
    dockerInfo.error = `Error reading Docker metadata: ${error.message}`;
  }

  return dockerInfo;
}

// Function to get server capabilities
function getServerCapabilities() {
  const cpus = os.cpus();
  const totalMemory = os.totalmem();
  const freeMemory = os.freemem();
  const usedMemory = totalMemory - freeMemory;

  return {
    timestamp: new Date().toISOString(),
    startTime: START_TIME.toISOString(),
    uptime: {
      seconds: Math.floor(process.uptime()),
      formatted: formatUptime(process.uptime())
    },
    server: {
      hostname: os.hostname(),
      platform: os.platform(),
      architecture: os.arch(),
      osType: os.type(),
      osRelease: os.release(),
      nodeVersion: process.version
    },
    cpu: {
      cores: cpus.length,
      model: cpus[0]?.model || 'Unknown',
      speed: cpus[0]?.speed || 0,
      details: cpus.map(cpu => ({
        model: cpu.model,
        speed: cpu.speed
      }))
    },
    memory: {
      total: formatBytes(totalMemory),
      free: formatBytes(freeMemory),
      used: formatBytes(usedMemory),
      usagePercentage: ((usedMemory / totalMemory) * 100).toFixed(2) + '%',
      raw: {
        totalBytes: totalMemory,
        freeBytes: freeMemory,
        usedBytes: usedMemory
      }
    },
    docker: getDockerMetadata()
  };
}

// Helper function to format bytes
function formatBytes(bytes) {
  const sizes = ['Bytes', 'KB', 'MB', 'GB', 'TB'];
  if (bytes === 0) return '0 Bytes';
  const i = Math.floor(Math.log(bytes) / Math.log(1024));
  return Math.round(bytes / Math.pow(1024, i) * 100) / 100 + ' ' + sizes[i];
}

// Helper function to format uptime
function formatUptime(seconds) {
  const days = Math.floor(seconds / 86400);
  const hours = Math.floor((seconds % 86400) / 3600);
  const minutes = Math.floor((seconds % 3600) / 60);
  const secs = Math.floor(seconds % 60);
  
  const parts = [];
  if (days > 0) parts.push(`${days}d`);
  if (hours > 0) parts.push(`${hours}h`);
  if (minutes > 0) parts.push(`${minutes}m`);
  parts.push(`${secs}s`);
  
  return parts.join(' ');
}

// Main endpoint
app.get('/', (req, res) => {
  res.json(getServerCapabilities());
});

// Start server
app.listen(PORT, '0.0.0.0', () => {
  console.log(`Server started at ${START_TIME.toISOString()}`);
  console.log(`Server is running on http://0.0.0.0:${PORT}`);
  console.log('Access the API at http://localhost:3000/');
});

