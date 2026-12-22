resource "random_string" "master_node_suffix" {
  count   = var.master_node_count
  length  = 6
  special = false
}

resource "time_sleep" "wait_30_seconds" {
  depends_on = [hcloud_server.master]

  create_duration = "30s"
}

resource "random_password" "rke2_token" {
  length  = 48
  special = false
}

resource "hcloud_server" "master" {
  depends_on = [
    hcloud_network_subnet.main
  ]
  count       = var.master_node_count
  name        = "${var.cluster_name}-master-${lower(random_string.master_node_suffix[count.index].result)}"
  server_type = var.master_node_server_type
  image       = var.master_node_image
  location    = element(var.node_locations, count.index)
  ssh_keys     = [hcloud_ssh_key.main.id]
  firewall_ids = var.firewall_ids
  # Applies to newly created servers only (see ignore_changes below). Existing
  # servers are moved into the group by hand while powered off.
  placement_group_id = var.spread_placement_groups ? hcloud_placement_group.master[0].id : null
  user_data = templatefile("${path.module}/scripts/rke-master.sh.tpl", {
    EXPOSE_METRICS       = var.cluster_configuration.monitoring_stack.preinstall || var.expose_kubernetes_metrics
    RKE_TOKEN            = random_password.rke2_token.result
    INITIAL_MASTER       = count.index == 0 && !local.cluster_loadbalancer_running
    CANAL_MANIFEST       = local.canal_manifest
    SERVER_ADDRESS       = hcloud_load_balancer.management_lb.ipv4
    INSTALL_RKE2_VERSION = var.rke2_version
    RKE2_CNI             = var.rke2_cni
    INGRESS_CONTROLLERS  = local.rke2_ingresses
    OIDC_URL             = "https://${local.oidc_issuer_subdomain}"
  })

  network {
    network_id = hcloud_network.main.id
    alias_ips  = []
  }

  provisioner "remote-exec" {
    inline = [
      "echo 'Waiting for cloud-init and the node setup to complete...'",
      "cloud-init status --wait > /dev/null || { tail -n 20 /var/log/cloud-init-output.log; exit 1; }",
      "for i in $(seq 1 540); do s=$(systemctl show -p ActiveState --value rke2-node-setup.service); [ \"$s\" = active ] || [ \"$s\" = failed ] && break; sleep 5; done",
      "systemctl is-active --quiet rke2-node-setup.service || { journalctl -u rke2-node-setup.service -n 30 --no-pager; exit 1; }",
      "echo 'Completed node setup!'"
    ]
    connection {
      type        = "ssh"
      host        = self.ipv4_address
      user        = "root"
      private_key = tls_private_key.machines.private_key_openssh
    }
  }

  lifecycle {
    ignore_changes = [
      user_data,
      image,
      server_type,
      placement_group_id
    ]
    create_before_destroy = true
  }
}

resource "random_string" "worker_node_suffix" {
  count   = var.worker_node_count
  length  = 6
  special = false
}

resource "hcloud_server" "worker" {
  depends_on = [
    hcloud_network_subnet.main
  ]
  count       = var.worker_node_count
  name        = "${var.cluster_name}-worker-${lower(random_string.worker_node_suffix[count.index].result)}"
  server_type = var.worker_node_server_type
  image       = var.worker_node_image
  location    = element(var.node_locations, count.index)
  ssh_keys     = [hcloud_ssh_key.main.id]
  firewall_ids = var.firewall_ids
  # Applies to newly created servers only (see ignore_changes below). Existing
  # servers are moved into the group by hand while powered off.
  placement_group_id = var.spread_placement_groups ? hcloud_placement_group.worker[0].id : null
  user_data = templatefile("${path.module}/scripts/rke-worker.sh.tpl", {
    RKE_TOKEN            = random_password.rke2_token.result
    SERVER_ADDRESS       = hcloud_load_balancer.management_lb.ipv4
    INSTALL_RKE2_VERSION = var.rke2_version
  })

  network {
    network_id = hcloud_network.main.id
    alias_ips  = []
  }

  provisioner "remote-exec" {
    inline = [
      "echo 'Waiting for cloud-init and the node setup to complete...'",
      "cloud-init status --wait > /dev/null || { tail -n 20 /var/log/cloud-init-output.log; exit 1; }",
      "for i in $(seq 1 540); do s=$(systemctl show -p ActiveState --value rke2-node-setup.service); [ \"$s\" = active ] || [ \"$s\" = failed ] && break; sleep 5; done",
      "systemctl is-active --quiet rke2-node-setup.service || { journalctl -u rke2-node-setup.service -n 30 --no-pager; exit 1; }",
      "echo 'Completed node setup!'"
    ]
    connection {
      type        = "ssh"
      host        = self.ipv4_address
      user        = "root"
      private_key = tls_private_key.machines.private_key_openssh
    }
  }

  lifecycle {
    ignore_changes = [
      user_data,
      image,
      server_type,
      placement_group_id
    ]
    create_before_destroy = true
  }
}
