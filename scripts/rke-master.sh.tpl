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
sudo systemctl start rke2-server.service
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
