variable "additional_tcp_services" {
  description = "List of port/service pairs"
  type = list(
    object({
      port    = string
      service = string
    })
  )
}

variable "enable_nginx_useproxy" {
  type        = bool
  default     = false
  description = "Defines whether the nginx useproxy should be enabled."
}

variable "ingress_nginx_config" {
  type        = map(string)
  default     = {}
  description = "Additional nginx ingress controller config options (e.g., hsts-max-age, large-client-header-buffers)."
}

###

variable "hetzner_token" {
  type        = string
  description = "Hetzner Cloud API Token"
}

variable "domain" {
  type        = string
  description = "Domain for the cluster"
}

variable "master_node_count" {
  type        = number
  default     = 1
  description = "value for the number of master nodes"
}

variable "worker_node_count" {
  type        = number
  default     = 0
  description = "value for the number of worker nodes"
}

variable "cluster_name" {
  type        = string
  default     = "rke2"
  description = "value for the cluster name"

  validation {
    condition     = regex("^[a-z0-9]{1,20}$", var.cluster_name) != null
    error_message = "The cluster name must be lowercase and alphanumeric and must not be longer than 20 characters."
  }
}

variable "rke2_version" {
  type        = string
  default     = ""
  description = "value for the rke2 version"
}

variable "rke2_cni" {
  type        = string
  default     = "canal"
  description = "CNI type to use for the cluster"

  validation {
    condition     = contains(["canal", "calico", "cilium", "none"], var.rke2_cni)
    error_message = "The value for CNI must be either 'canal', 'cilium', 'calico' or 'none'."
  }
}

variable "generate_ssh_key_file" {
  type        = bool
  default     = false
  description = "Defines whether the generated ssh key should be stored as local file."
}

variable "lb_location" {
  type        = string
  default     = "hel1"
  description = "Define the location for the management cluster loadbalancer."
}

variable "management_lb_type" {
  type        = string
  default     = "lb21"
  description = "Define the management load balancer type (lb11 = 5 services, lb21 = 10 services, lb31 = 25 services)."
}

variable "web_lb_type" {
  type        = string
  default     = "lb11"
  description = "Define the web load balancer type (lb11 = 5 services, lb21 = 10 services, lb31 = 25 services)."
}

variable "additional_lb_service_ports" {
  type        = list(string)
  default     = []
  description = "Define additional service ports for the management cluster loadbalancer."
}

variable "additional_web_lb_service_ports" {
  type        = list(string)
  default     = []
  description = "Define additional service ports for the management cluster loadbalancer."
}

variable "network_zone" {
  type        = string
  default     = "eu-central"
  description = "Define the network location for the cluster."
}

variable "network_address" {
  type        = string
  default     = "10.0.0.0/16"
  description = "Define the network for the cluster in CIDR format (e.g,. '10.0.0.0/16')."
}

variable "node_locations" {
  type        = list(string)
  default     = ["hel1", "nbg1", "fsn1"]
  description = "Define the location in which nodes will be deployed. (Most be in the same network zone.)"
}

variable "master_node_image" {
  type        = string
  default     = "ubuntu-22.04"
  description = "Define the image for the master nodes."
}

variable "master_node_server_type" {
  type        = string
  default     = "cpx21"
  description = "Define the server type for the master nodes."
}

variable "worker_node_image" {
  type        = string
  default     = "ubuntu-22.04"
  description = "Define the image for the worker nodes."
}

variable "worker_node_server_type" {
  type        = string
  default     = "cpx21"
  description = "Define the server type for the worker nodes."
}

variable "cluster_configuration" {
  type = object({
    hcloud_controller = optional(object({
      version    = optional(string, "1.19.0")
      preinstall = optional(bool, true)
    }), {})
    monitoring_stack = optional(object({
      kube_prom_stack_version = optional(string, "45.25.0")
      loki_stack_version      = optional(string, "2.9.10")
      preinstall              = optional(bool, false)
    }), {})
    istio_service_mesh = optional(object({
      version    = optional(string, "1.18.0")
      preinstall = optional(bool, false)
    }), {})
    tracing_stack = optional(object({
      tempo_version = optional(string, "1.3.1")
      preinstall    = optional(bool, false)
    }), {})
    cert_manager = optional(object({
      version                         = optional(string, "1.13.3")
      preinstall                      = optional(bool, true)
      use_for_preinstalled_components = optional(bool, true)
    }), {})
    self_maintenance = optional(object({
      system_upgrade_controller_version = optional(string, "0.13.4")
    }), {})
  })
  default     = {}
  description = "Define the cluster configuration. (See README.md for more information.)"

  validation {
    condition     = (var.cluster_configuration.monitoring_stack.preinstall == true && var.cluster_configuration.istio_service_mesh.preinstall == true) || var.cluster_configuration.tracing_stack.preinstall == false
    error_message = "The tracing stack can only be installed if the monitoring stack and the istio service mesh are installed."
  }
}

variable "enable_nginx_modsecurity_waf" {
  type        = bool
  default     = false
  description = "Defines whether the nginx modsecurity waf should be enabled."
}

variable "expose_kubernetes_metrics" {
  type        = bool
  default     = false
  description = "Defines whether the kubernetes metrics (scheduler, etcd, ...) should be exposed on the nodes."
}

variable "create_cloudflare_dns_record" {
  type        = bool
  default     = false
  description = "Defines whether a cloudflare dns record should be created for the cluster nodes."
}

variable "cloudflare_token" {
  type        = string
  default     = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
  description = "The Cloudflare API token. (Required if create_cloudflare_dns_record is true.)"
}

variable "cloudflare_zone_id" {
  type        = string
  default     = ""
  description = "The Cloudflare zone id. (Required if create_cloudflare_dns_record is true.)"
}

variable "letsencrypt_issuer" {
  type        = string
  default     = ""
  description = "The email to send notifications regarding let's encrypt."
}

variable "enable_auto_os_updates" {
  type        = bool
  default     = true
  description = "Whether the OS should be updated automatically."
}

variable "enable_auto_kubernetes_updates" {
  type        = bool
  default     = true
  description = "Whether the kubernetes version should be updated automatically."
}

variable "preinstall_gateway_api_crds" {
  type        = bool
  default     = false
  description = "Whether the gateway api crds should be preinstalled."
}

variable "gateway_api_version" {
  type        = string
  default     = "v0.7.1"
  description = "The version of the gateway api to install."
}

variable "expose_oidc_issuer_url" {
  type        = bool
  default     = false
  description = "The exposed oidc issuer url. (If set enables oidc)"
}

variable "firewall_ids" {
  type        = list(number)
  default     = []
  description = "IDs of Hetzner Cloud Firewalls to attach to all master and worker nodes at creation time. Firewalls only filter the public interfaces; cluster traffic on the private network is unaffected."
}

variable "spread_placement_groups" {
  type        = bool
  default     = false
  description = "Create one spread placement group for masters and one for workers, so each node runs on its own physical host. Only newly created servers join automatically; existing servers must be added while powered off (hcloud server add-to-placement-group). At most 10 servers per group, including the extra server create_before_destroy adds while a node is replaced. Do not switch this off while servers are in the groups; remove them from the groups first (hcloud server remove-from-placement-group)."
}

variable "canal_flannel_iface_regex" {
  type        = string
  default     = ""
  description = "Regex for the interface flannel (canal) uses for VXLAN between nodes, e.g. \"^(enp7s0|ens10)$\" for the Hetzner private network. Empty keeps the chart default (interface with the default route = public)."
}

variable "canal_veth_mtu" {
  type        = number
  default     = null
  description = "Pod veth MTU for canal (calico.vethuMTU). Set to 1400 when VXLAN runs over the Hetzner private network (MTU 1450)."
}

variable "ingress_on_control_plane" {
  type        = bool
  default     = false
  description = "Let the ingress controller DaemonSets tolerate the control-plane NoSchedule taint, so ingress pods (hostPorts 80/443 and additional_tcp_services) also run on the masters behind the management LB. Other workloads stay off the masters."
}

variable "management_lb_http" {
  type        = bool
  default     = true
  description = "Expose port 80 (proxy protocol) on the management LB, forwarded to the ingress on the masters. Needed e.g. for HTTP-01 challenges of hostnames that point at the management LB. Requires ingress_on_control_plane to be useful."
}

variable "management_lb_https" {
  type        = bool
  default     = true
  description = "Expose port 443 (proxy protocol) on the management LB, forwarded to the ingress on the masters. Not needed when all sites point at the web LB."
}

variable "nodelocal_dns_cache" {
  type        = bool
  default     = false
  description = "Run NodeLocal DNSCache (rke2-coredns nodelocal) on every node. Pods then resolve on their own node, so a CoreDNS pod on a failed node no longer swallows queries until the node turns NotReady. Assumes kube-proxy in iptables mode (the RKE2 default)."
}

variable "ingress_controller" {
  type        = string
  default     = "ingress-nginx"
  description = "Ingress controllers RKE2 deploys: ingress-nginx, traefik, or dual (both, to migrate). Written to the config of new servers only; on existing servers set ingress-controller in /etc/rancher/rke2/config.yaml by hand and restart rke2-server. Traefik uses host ports 8000/8443 and, for additional_tcp_services, port + 10000, so it can run next to ingress-nginx; like ingress-nginx, it serves ingresses without a class."

  validation {
    condition     = contains(["ingress-nginx", "dual", "traefik"], var.ingress_controller)
    error_message = "ingress_controller must be ingress-nginx, dual or traefik."
  }
}

variable "lb_ingress_target" {
  type        = string
  default     = "ingress-nginx"
  description = "Ingress controller the load balancers forward HTTP(S) and additional_tcp_services to (ingress-nginx or traefik). Only the destination ports change."

  validation {
    condition     = contains(["ingress-nginx", "traefik"], var.lb_ingress_target)
    error_message = "lb_ingress_target must be ingress-nginx or traefik."
  }
}

variable "traefik_hsts_max_age" {
  type        = number
  default     = 0
  description = "Strict-Transport-Security max-age (with includeSubDomains) that Traefik adds to all HTTPS responses; 0 disables it."
}

variable "traefik_read_timeout" {
  type        = string
  default     = "300s"
  description = "Longest time Traefik allows for reading a whole request, body included, on the HTTP(S) entrypoints. Traefik's own default of 60s cuts off slow uploads that ingress-nginx lets through."
}
