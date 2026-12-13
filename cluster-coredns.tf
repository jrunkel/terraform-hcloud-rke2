# Optional rke2-coredns configuration, only rendered when NodeLocal DNSCache is
# enabled, so existing clusters are unchanged by default.
#
# With kube-proxy in iptables mode, node-local-dns also binds the cluster DNS
# service IP on each node, so pods keep their resolv.conf and need no restart.
resource "kubectl_manifest" "coredns_configuration" {
  count      = var.nodelocal_dns_cache ? 1 : 0
  depends_on = [hcloud_load_balancer_service.management_lb_k8s_service]
  yaml_body  = file("${path.module}/templates/values/coredns.yaml")
}
