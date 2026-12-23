resource "hcloud_load_balancer" "management_lb" {
  name               = "${var.cluster_name}-management-lb"
  load_balancer_type = var.management_lb_type
  location           = var.lb_location
  labels = {
    "rke2" = "management"
  }
}

resource "hcloud_load_balancer_network" "management_lb_network_registration" {
  load_balancer_id = hcloud_load_balancer.management_lb.id
  subnet_id        = hcloud_network_subnet.main.id
}

resource "hcloud_load_balancer_target" "management_lb_targets" {

  count            = var.master_node_count
  type             = "server"
  load_balancer_id = hcloud_load_balancer.management_lb.id
  server_id        = hcloud_server.master[count.index].id
  use_private_ip   = true
  depends_on = [
    hcloud_load_balancer_network.management_lb_network_registration
  ]
}

resource "hcloud_load_balancer_service" "management_lb_tcp_80_service" {
  count            = var.management_lb_http ? 1 : 0
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = 80
  destination_port = local.lb_http_port
  depends_on       = [hcloud_load_balancer_target.management_lb_targets]
  proxyprotocol    = true

  health_check {
    protocol = "tcp"
    port     = local.lb_http_port
    interval = 15
    timeout  = 10
    retries  = 3
  }
}

resource "hcloud_load_balancer_service" "management_lb_tcp_https_service" {
  count            = var.management_lb_https ? 1 : 0
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = 443
  destination_port = local.lb_https_port
  proxyprotocol    = true
  depends_on       = [hcloud_load_balancer_target.management_lb_targets]

  health_check {
    protocol = "tcp"
    port     = local.lb_https_port
    interval = 15
    timeout  = 10
    retries  = 3
  }
}


resource "hcloud_load_balancer_service" "management_lb_k8s_service" {
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = 6443
  destination_port = 6443
  depends_on       = [hcloud_load_balancer_target.management_lb_targets, hcloud_server.worker]
}

resource "hcloud_load_balancer_service" "management_lb_ssh_service" {
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = 22
  destination_port = 22
  depends_on       = [hcloud_load_balancer_target.management_lb_targets]

  # On a new cluster the LB refuses connections until its health checks pass.
  # Wait for that here (Terraform retries the connection until the timeout),
  # so data.remote_file.kubeconfig does not fail. Runs only on creation.
  provisioner "remote-exec" {
    inline = ["true"]
    connection {
      type        = "ssh"
      host        = local.management_lb_ipv4
      user        = "root"
      private_key = tls_private_key.machines.private_key_openssh
      timeout     = "10m"
    }
  }
}

resource "hcloud_load_balancer_service" "management_lb_register_service" {
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = 9345
  destination_port = 9345
  depends_on       = [hcloud_load_balancer_target.management_lb_targets]
}

resource "hcloud_load_balancer_service" "management_lb_service" {
  for_each         = toset(var.additional_lb_service_ports)
  load_balancer_id = hcloud_load_balancer.management_lb.id
  protocol         = "tcp"
  listen_port      = tonumber(each.value)
  destination_port = local.lb_tcp_destination[each.value]
  depends_on       = [hcloud_load_balancer_target.management_lb_targets]

  health_check {
    protocol = "tcp"
    port     = local.lb_tcp_destination[each.value]
    interval = 15
    timeout  = 10
    retries  = 3
  }
}

moved {
  from = hcloud_load_balancer_service.management_lb_tcp_80_service
  to   = hcloud_load_balancer_service.management_lb_tcp_80_service[0]
}

moved {
  from = hcloud_load_balancer_service.management_lb_tcp_https_service
  to   = hcloud_load_balancer_service.management_lb_tcp_https_service[0]
}
