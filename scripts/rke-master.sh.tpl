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
%{ if INITIAL_MASTER }
token: ${RKE_TOKEN}
%{ else }
server: https://${SERVER_ADDRESS}:9345
token: ${RKE_TOKEN}
%{ endif }
tls-san:
  - ${SERVER_ADDRESS}
cloud-provider-name: external
cni: ${RKE2_CNI}
ingress-controller:
%{ for c in INGRESS_CONTROLLERS ~}
  - ${c}
%{ endfor ~}
node-ip: $NODE_IP
node-taint:
  - "node-role.kubernetes.io/control-plane:NoSchedule"
%{ if EXPOSE_METRICS }
etcd-expose-metrics: true
kube-controller-manager-arg:
  - "bind-address=0.0.0.0"
kube-scheduler-arg:
  - "bind-address=0.0.0.0"
kube-proxy:
  - "bind-address=0.0.0.0"
%{ endif }
%{ if OIDC_URL != null }
kube-apiserver-arg:
  - anonymous-auth=true
  - api-audiences=${OIDC_URL},https://kubernetes.default.svc.cluster.local,rke2
  - service-account-issuer=${OIDC_URL}
  - service-account-jwks-uri=${OIDC_URL}/openid/v1/jwks
%{ endif }
EOF

%{ if INITIAL_MASTER && CANAL_MANIFEST != "" ~}
# Bootstrap the canal config (private-network VXLAN, MTU) so canal starts with
# it instead of on the public interface. RKE2 re-applies files in this
# directory at every start, which would later override changes made through
# Terraform, so the file is removed again once RKE2 has applied it. Removing it
# (and its Addon record) does not delete the object; Terraform then owns it.
mkdir -p /var/lib/rancher/rke2/server/manifests
cat <<'CANAL_EOF' > /var/lib/rancher/rke2/server/manifests/zz-bootstrap-canal.yaml
${CANAL_MANIFEST}
CANAL_EOF
%{ endif ~}
sudo curl -sfL https://get.rke2.io | INSTALL_RKE2_VERSION="${INSTALL_RKE2_VERSION}" sh -
sudo systemctl enable rke2-server.service
%{ if INITIAL_MASTER ~}
sudo systemctl start rke2-server.service
%{ else ~}
# Joining nodes reach the cluster only through the management load balancer,
# which Terraform sets up after all masters exist. Do not wait for RKE2 to
# join here; it retries on its own until the load balancer is ready.
sudo systemctl start --no-block rke2-server.service
%{ endif ~}
%{ if INITIAL_MASTER && CANAL_MANIFEST != "" ~}

KUBECTL="/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml"
for i in $(seq 1 60); do
  $KUBECTL -n kube-system get helmchartconfig rke2-canal >/dev/null 2>&1 && break
  sleep 5
done
# Always removed, even after a timeout: worst case is the old behaviour
# (config applied later by Terraform, canal restart needed).
rm -f /var/lib/rancher/rke2/server/manifests/zz-bootstrap-canal.yaml
$KUBECTL -n kube-system delete addon zz-bootstrap-canal --ignore-not-found >/dev/null 2>&1 || true
%{ endif ~}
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
