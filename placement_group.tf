# Spread placement groups put every server of a group on its own physical
# host, so one host failure takes out at most one master and one worker.
# Hetzner allows at most 10 servers per spread group.
resource "hcloud_placement_group" "master" {
  count = var.spread_placement_groups ? 1 : 0
  name  = "${var.cluster_name}-master-spread"
  type  = "spread"
}

resource "hcloud_placement_group" "worker" {
  count = var.spread_placement_groups ? 1 : 0
  name  = "${var.cluster_name}-worker-spread"
  type  = "spread"
}
