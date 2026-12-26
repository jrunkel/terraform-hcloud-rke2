locals {
  # Traefik listens on other host ports than ingress-nginx, so both can run
  # side by side; the load balancers pick one by their destination ports.
  traefik_web_port       = 8000
  traefik_websecure_port = 8443
  traefik_tcp_port_shift = 10000

  traefik_tcp_services = [
    for s in var.additional_tcp_services == null ? [] : var.additional_tcp_services : {
      port         = tonumber(s.port)
      host_port    = tonumber(s.port) + local.traefik_tcp_port_shift
      namespace    = split("/", s.service)[0]
      name         = split(":", split("/", s.service)[1])[0]
      service_port = tonumber(split(":", s.service)[1])
    }
  ]

  lb_to_traefik = var.lb_ingress_target == "traefik"
  lb_http_port  = local.lb_to_traefik ? local.traefik_web_port : 80
  lb_https_port = local.lb_to_traefik ? local.traefik_websecure_port : 443
  lb_tcp_destination = {
    for p in var.additional_lb_service_ports : p =>
    tonumber(p) + (local.lb_to_traefik && contains([for s in local.traefik_tcp_services : s.port], tonumber(p)) ? local.traefik_tcp_port_shift : 0)
  }
  rke2_ingresses = var.ingress_controller == "dual" ? ["ingress-nginx", "traefik"] : [var.ingress_controller]
}

resource "kubectl_manifest" "ingress_configuration" {
  count      = var.ingress_controller != "traefik" ? 1 : 0
  depends_on = [hcloud_load_balancer_service.management_lb_k8s_service]
  yaml_body = templatefile("${path.module}/templates/values/ingress_controller.yaml", {
    USESECUR     = var.enable_nginx_modsecurity_waf,
    USEPROXY     = var.enable_nginx_useproxy,
    SERVICES     = var.additional_tcp_services,
    NGINX_CONFIG = var.ingress_nginx_config,
    TOLERATE_CP  = var.ingress_on_control_plane
  })
}

moved {
  from = kubectl_manifest.ingress_configuration
  to   = kubectl_manifest.ingress_configuration[0]
}

resource "kubectl_manifest" "traefik_configuration" {
  count      = var.ingress_controller != "ingress-nginx" ? 1 : 0
  depends_on = [hcloud_load_balancer_service.management_lb_k8s_service]
  yaml_body = templatefile("${path.module}/templates/values/traefik.yaml", {
    WEB_PORT       = local.traefik_web_port,
    WEBSECURE_PORT = local.traefik_websecure_port,
    PROXY_CIDR     = var.network_address,
    HSTS_MAX_AGE   = var.traefik_hsts_max_age,
    READ_TIMEOUT   = var.traefik_read_timeout,
    TCP_SERVICES   = local.traefik_tcp_services,
    TOLERATE_CP    = var.ingress_on_control_plane
  })
}
