#! /bin/bash

# The node setup runs as a systemd service once cloud-init has finished, not in
# this user-data script. The private network is attached only after the server
# has started, so its interface can show up after cloud-init has configured the
# network. cloud-init installs the handler for such interfaces at its very end,
# after this script; a long-running script here would delay it.
mkdir -p /usr/local/lib/rke2-node-setup
cat <<'SETUP_EOF' > /usr/local/lib/rke2-node-setup/setup.sh
#! /bin/bash

NODE_IP=""

while [[ "$NODE_IP" = "" ]]
do
  NODE_IP=$(curl -s http://169.254.169.254/hetzner/v1/metadata/private-networks | grep "ip:" | cut -f 3 -d" ")
done

# An interface that showed up before cloud-init's hotplug handler was installed
# is not configured. Replay the "add" events of network devices so the handler
# sees it. Only when NODE_IP is missing, so a configured node is left alone.
if ! ip -4 -o addr show | grep -q " $NODE_IP/"; then
  udevadm trigger --action=add --subsystem-match=net
  udevadm settle
fi

# RKE2 needs NODE_IP on an interface. If it is still missing, stop with a clear
# error instead of letting RKE2 retry forever.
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
# Joining nodes reach the cluster only through the management load balancer,
# which Terraform sets up after all masters exist. Do not wait for RKE2 to
# join here; it retries on its own until the load balancer is ready.
sudo systemctl start --no-block rke2-agent.service
SETUP_EOF
chmod 700 /usr/local/lib/rke2-node-setup/setup.sh

cat <<'UNIT_EOF' > /etc/systemd/system/rke2-node-setup.service
[Unit]
Description=Set up RKE2 on this node (once, after cloud-init)
After=cloud-final.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/lib/rke2-node-setup/setup.sh
UNIT_EOF
systemctl daemon-reload
systemctl start --no-block rke2-node-setup.service
