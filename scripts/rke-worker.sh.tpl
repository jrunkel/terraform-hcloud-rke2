#! /bin/bash

NODE_IP=""

while [[ "$NODE_IP" = "" ]]
do
  NODE_IP=$(curl -s http://169.254.169.254/hetzner/v1/metadata/private-networks | grep "ip:" | cut -f 3 -d" ")
done

# RKE2 needs NODE_IP on an interface. If the private network interface is not
# configured by then, stop with a clear error instead of letting RKE2 retry
# forever (a late interface is not configured by the OS once this runs).
for i in $(seq 1 60)
do
  ip -4 -o addr show | grep -q " $NODE_IP/" && break
  if [[ $i -eq 60 ]]; then
    echo "ERROR: private IP $NODE_IP is not configured on any interface (ip -br addr):" >&2
    ip -br addr >&2
    exit 1
  fi
  sleep 5
done

mkdir -p /etc/rancher/rke2
cat <<EOF > /etc/rancher/rke2/config.yaml
server: https://${SERVER_ADDRESS}:9345
token: ${RKE_TOKEN}
cloud-provider-name: external
node-ip: $NODE_IP
EOF

sudo curl -sfL https://get.rke2.io | INSTALL_RKE2_TYPE="agent" INSTALL_RKE2_VERSION="${INSTALL_RKE2_VERSION}" sh -
sudo systemctl enable rke2-agent.service
sudo systemctl start rke2-agent.service