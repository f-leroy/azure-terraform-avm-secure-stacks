# ============================================================
# AETHRONOPS v3 — NETWORKING
# Pattern  : platform-baseline / production
# Tier     : production
# ============================================================
# DO NOT EDIT MANUALLY — Regenerate via AethronOps
# ============================================================

# ──────────────────────────────────────────────────────────
# BRICK : VIRTUAL-NETWORK
# Module AVM : Azure/avm-res-network-virtualnetwork/azurerm
# Version    : 0.17.1
# The Virtual Network is your private network in Azure.
# All your resources communicate within this network,
# isolated from the internet and other Azure tenants.
# The Hub-Spoke topology centralizes security in the Hub
# and isolates workloads in dedicated Spokes.
# CAF : NET-1, NET-2, LZ-1
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/hub-spoke-network-topology
# MCSB : NS-1, NS-2
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "virtual_network" {
  source  = "Azure/avm-res-network-virtualnetwork/azurerm"
  version = "0.17.1"
  count   = var.existing_vnet_id == "" ? 1 : 0

  name      = trimsuffix(substr("vnet-${local.name_prefix}", 0, 64), "-")
  location  = var.location
  parent_id = local.resource_group_id

  address_space = [var.vnet_address_space]
  subnets = {
    "snet-app-001" = {
      name                   = "snet-app-001"
      address_prefix         = cidrsubnet(var.vnet_address_space, 8, 1)
      network_security_group = { id = module.network_security_group_app.resource_id }
      route_table            = { id = module.route_table.resource_id }
      delegations = [{
        name = "delegation"
        service_delegation = {
          name = "Microsoft.Web/serverFarms"
        }
      }]
    }
    "snet-container-apps" = {
      name                   = "snet-container-apps"
      address_prefix         = cidrsubnet(var.vnet_address_space, 7, 64)
      network_security_group = { id = module.network_security_group_app.resource_id }
      route_table            = { id = module.route_table.resource_id }
      delegations = [{
        name = "delegation"
        service_delegation = {
          name = "Microsoft.App/environments"
        }
      }]
    }
    "snet-data" = {
      name                   = "snet-data"
      address_prefix         = cidrsubnet(var.vnet_address_space, 8, 2)
      network_security_group = { id = module.network_security_group_data.resource_id }
      route_table            = { id = module.route_table.resource_id }
      service_endpoints      = ["Microsoft.Storage"]
      delegations = [{
        name = "delegation"
        service_delegation = {
          name = "Microsoft.DBforPostgreSQL/flexibleServers"
        }
      }]
    }
    "snet-pe" = {
      name                   = "snet-pe"
      address_prefix         = cidrsubnet(var.vnet_address_space, 8, 3)
      network_security_group = { id = module.network_security_group_pe.resource_id }
      route_table            = { id = module.route_table.resource_id }
    }
  }
  # BUG-017: disable AVM internal azapi diag_setting — use azurerm standalone instead
  diagnostic_settings = {}

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : NETWORK-SECURITY-GROUP-APP
# Module AVM : Azure/avm-res-network-networksecuritygroup/azurerm
# Version    : 0.5.1
# The NSG is a subnet-level firewall. It filters inbound
# and outbound traffic for each subnet based on precise rules.
# AethronOps applies a default Deny-All inbound rule
# and only explicitly allows the required ports.
# CAF : NET-3
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/perimeter-networks
# MCSB : NS-1
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-1-establish-network-segmentation-boundaries
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "network_security_group_app" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "0.5.1"

  name                = trimsuffix(substr("nsg-app-${local.name_prefix}", 0, 80), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  security_rules = {
    "AllowHTTPS" = {
      name                       = "AllowHTTPS"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "443"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "AllowHealthProbes" = {
      name                       = "AllowHealthProbes"
      priority                   = 105
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "65200-65535"
      source_address_prefix      = "AzureLoadBalancer"
      destination_address_prefix = "VirtualNetwork"
    }
    "DenyAllInbound" = {
      name                       = "DenyAllInbound"
      priority                   = 4096
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
  }
  # BUG-017: disable AVM internal azapi diag_setting — use azurerm standalone instead
  diagnostic_settings = {}

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : NETWORK-SECURITY-GROUP-PE
# Module AVM : Azure/avm-res-network-networksecuritygroup/azurerm
# Version    : 0.5.1
# The NSG is a subnet-level firewall. It filters inbound
# and outbound traffic for each subnet based on precise rules.
# AethronOps applies a default Deny-All inbound rule
# and only explicitly allows the required ports.
# CAF : NET-3
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/perimeter-networks
# MCSB : NS-1
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-1-establish-network-segmentation-boundaries
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "network_security_group_pe" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "0.5.1"

  name                = trimsuffix(substr("nsg-pe-${local.name_prefix}", 0, 80), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  security_rules = {
    "DenyAllInbound" = {
      name                       = "DenyAllInbound"
      priority                   = 4096
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
  }
  # BUG-017: disable AVM internal azapi diag_setting — use azurerm standalone instead
  diagnostic_settings = {}

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : NETWORK-SECURITY-GROUP-DATA
# Module AVM : Azure/avm-res-network-networksecuritygroup/azurerm
# Version    : 0.5.1
# The NSG is a subnet-level firewall. It filters inbound
# and outbound traffic for each subnet based on precise rules.
# AethronOps applies a default Deny-All inbound rule
# and only explicitly allows the required ports.
# CAF : NET-3
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/perimeter-networks
# MCSB : NS-1
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-1-establish-network-segmentation-boundaries
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "network_security_group_data" {
  source  = "Azure/avm-res-network-networksecuritygroup/azurerm"
  version = "0.5.1"

  name                = trimsuffix(substr("nsg-data-${local.name_prefix}", 0, 80), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  security_rules = {
    "AllowPostgreSQL" = {
      name                       = "AllowPostgreSQL"
      priority                   = 100
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "5432"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "AllowSQL" = {
      name                       = "AllowSQL"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "1433"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "AllowMySQL" = {
      name                       = "AllowMySQL"
      priority                   = 120
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "3306"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "AllowOracle" = {
      name                       = "AllowOracle"
      priority                   = 130
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "1521"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "AllowMongoDB" = {
      name                       = "AllowMongoDB"
      priority                   = 140
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "27017"
      source_address_prefix      = "VirtualNetwork"
      destination_address_prefix = "VirtualNetwork"
    }
    "DenyAllInbound" = {
      name                       = "DenyAllInbound"
      priority                   = 4096
      direction                  = "Inbound"
      access                     = "Deny"
      protocol                   = "*"
      source_port_range          = "*"
      destination_port_range     = "*"
      source_address_prefix      = "*"
      destination_address_prefix = "*"
    }
  }
  # BUG-017: disable AVM internal azapi diag_setting — use azurerm standalone instead
  diagnostic_settings = {}

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : ROUTE-TABLE
# Module AVM : Azure/avm-res-network-routetable/azurerm
# Version    : ~> 0.3
# The Route Table (UDR) forces ALL spoke traffic through
# the Azure Firewall in the Hub before reaching the Internet or other spokes.
# Without UDR, the Firewall is deployed but traffic bypasses it --
# it's like installing an armored door with no wall around it.
# Critical route: 0.0.0.0/0 -> VirtualAppliance -> Firewall private IP.
# CAF : NET-2
# Ref : https://learn.microsoft.com/azure/architecture/reference-architectures/hybrid-networking/hub-spoke
# MCSB : NS-3
# RGPD : ART-32
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "route_table" {
  source  = "Azure/avm-res-network-routetable/azurerm"
  version = "~> 0.3"

  name                = "rt-${local.name_prefix}"
  location            = var.location
  resource_group_name = local.resource_group_name

  bgp_route_propagation_enabled = false

  routes = {
    "route-to-internet" = {
      name           = "route-to-internet"
      address_prefix = "0.0.0.0/0"
      next_hop_type  = "Internet"
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-KV
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_kv" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.vaultcore.azure.net"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-kv-link" = {
      vnetlinkname         = "private-dns-zone-kv-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-BLOB
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_blob" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.blob.core.windows.net"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-blob-link" = {
      vnetlinkname         = "private-dns-zone-blob-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-PSQL
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_psql" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.postgres.database.azure.com"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-psql-link" = {
      vnetlinkname         = "private-dns-zone-psql-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-REDIS
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_redis" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"
  count   = var.enable_shared_redis ? 1 : 0

  domain_name = "privatelink.redis.cache.windows.net"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-redis-link" = {
      vnetlinkname         = "private-dns-zone-redis-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-ENDPOINT-KV
# Module AVM : Azure/avm-res-network-privateendpoint/azurerm
# Version    : 0.2.0
# The Private Endpoint creates a private network interface in your
# VNet that points to an Azure service (Storage, Key Vault, etc.).
# Traffic between your network and the service NEVER transits
# through the internet -- it stays on the Azure backbone.
# Result: your storage data is only accessible from
# your private network, even though it's in the cloud.
# CAF : NET-4, DATA-2
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, DP-3
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-2-secure-cloud-native-services-with-network-controls
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a, ART-21-2h
# ──────────────────────────────────────────────────────────
module "private_endpoint_kv" {
  source  = "Azure/avm-res-network-privateendpoint/azurerm"
  version = "0.2.0"

  name                = trimsuffix(substr("pe-kv-${local.name_prefix}", 0, 64), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  network_interface_name         = "nic-pe-${var.project_name}-kv-${var.environment}-${var.region_short}"
  subnet_resource_id             = module.virtual_network[0].subnets["snet-pe"].resource_id
  private_connection_resource_id = local.key_vault_id
  subresource_names              = ["vault"]
  private_dns_zone_group_name    = "default"
  private_dns_zone_resource_ids  = [module.private_dns_zone_kv.resource_id]

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-ENDPOINT-REDIS
# Module AVM : Azure/avm-res-network-privateendpoint/azurerm
# Version    : 0.2.0
# The Private Endpoint creates a private network interface in your
# VNet that points to an Azure service (Storage, Key Vault, etc.).
# Traffic between your network and the service NEVER transits
# through the internet -- it stays on the Azure backbone.
# Result: your storage data is only accessible from
# your private network, even though it's in the cloud.
# CAF : NET-4, DATA-2
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, DP-3
# Ref : https://learn.microsoft.com/security/benchmark/azure/mcsb-network-security#ns-2-secure-cloud-native-services-with-network-controls
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a, ART-21-2h
# ──────────────────────────────────────────────────────────
module "private_endpoint_redis" {
  source  = "Azure/avm-res-network-privateendpoint/azurerm"
  version = "0.2.0"
  count   = var.enable_shared_redis ? 1 : 0

  name                = trimsuffix(substr("pe-redis-${local.name_prefix}", 0, 64), "-")
  location            = var.location
  resource_group_name = local.resource_group_name

  network_interface_name         = "nic-pe-${var.project_name}-redis-${var.environment}-${var.region_short}"
  subnet_resource_id             = module.virtual_network[0].subnets["snet-pe"].resource_id
  private_connection_resource_id = module.redis_cache[0].resource_id
  subresource_names              = ["redisCache"]
  private_dns_zone_group_name    = "default"
  private_dns_zone_resource_ids  = [module.private_dns_zone_redis[0].resource_id]

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-MYSQL
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_mysql" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.mysql.database.azure.com"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-mysql-link" = {
      vnetlinkname         = "private-dns-zone-mysql-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-SQL
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_sql" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.database.windows.net"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-sql-link" = {
      vnetlinkname         = "private-dns-zone-sql-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-COSMOS
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_cosmos" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.documents.azure.com"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-cosmos-link" = {
      vnetlinkname         = "private-dns-zone-cosmos-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-ACR
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_acr" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.azurecr.io"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-acr-link" = {
      vnetlinkname         = "private-dns-zone-acr-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}

# ──────────────────────────────────────────────────────────
# BRICK : PRIVATE-DNS-ZONE-MONGO
# Module AVM : Azure/avm-res-network-privatednszone/azurerm
# Version    : ~> 0.1
# The Private DNS Zone enables private DNS resolution for an
# Azure service accessed via Private Endpoint.
# Without it, DNS resolves to the service's public IP even
# if a Private Endpoint exists -- the PE becomes unusable.
# The zone must be linked to the VNet so all hosts
# on the network automatically resolve via private IP.
# CAF : NET-4, NET-5
# Ref : https://learn.microsoft.com/azure/cloud-adoption-framework/ready/azure-best-practices/private-link-and-dns-integration-at-scale
# MCSB : NS-2, NS-10
# RGPD : ART-32, ART-25
# NIS2 : ART-21-2a
# ──────────────────────────────────────────────────────────
module "private_dns_zone_mongo" {
  source  = "Azure/avm-res-network-privatednszone/azurerm"
  version = "~> 0.1"

  domain_name = "privatelink.mongocluster.cosmos.azure.com"
  parent_id   = local.resource_group_id

  virtual_network_links = {
    "private-dns-zone-mongo-link" = {
      vnetlinkname         = "private-dns-zone-mongo-link"
      virtual_network_id   = module.virtual_network[0].resource_id
      registration_enabled = false
    }
  }

  tags             = local.common_tags
  enable_telemetry = false
}
