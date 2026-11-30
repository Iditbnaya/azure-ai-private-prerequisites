import { checkedNetwork } from 'deployment-functions.bicep'

@description('Azure region for the deployment')
param location string
param tags object = {}

@description('The name of the virtual network')
param vnetName string

@description('The name of Agents Subnet')
param agentSubnetName string = 'agent-subnet'

@description('The name of Hub subnet')
param peSubnetName string = 'pe-subnet'

@description('Address space for the VNet')
param vnetAddressPrefix string

@description('Address prefix for the agent subnet')
param agentSubnetPrefix string

@description('Address prefix for the private endpoint subnet')
param peSubnetPrefix string

// ===== NEW: Firewall / UDR parameters =====
@description('Private IP of the Azure Firewall to route all traffic through. Leave empty to skip UDR creation.')
param firewallPrivateIp string = ''
param routeTableName string = ''

// Defaults
var network = checkedNetwork(vnetAddressPrefix, agentSubnetPrefix, peSubnetPrefix)

// ===== NEW: Route Table forcing all traffic to firewall =====
resource routeTable 'Microsoft.Network/routeTables@2024-05-01' = if (!empty(firewallPrivateIp)) {
  name: empty(routeTableName) ? '${vnetName}-agent-udr' : routeTableName
  location: location
  tags: tags
  properties: {
    disableBgpRoutePropagation: false
    routes: [
      {
        name: 'default-to-firewall'
        properties: {
          addressPrefix: '0.0.0.0/0'
          nextHopType: 'VirtualAppliance'
          nextHopIpAddress: firewallPrivateIp
        }
      }
    ]
  }
}

resource virtualNetwork 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        network.vnet
      ]
    }
    subnets: [
      {
        name: agentSubnetName
        properties: {
          addressPrefix: network.agent
          // MODIFIED: disable default outbound access (private subnet)
          defaultOutboundAccess: false
          // MODIFIED: attach UDR to force traffic through firewall
          routeTable: !empty(firewallPrivateIp) ? { id: routeTable.id } : null
          delegations: [
            {
              name: 'Microsoft.App/environments'
              properties: {
                serviceName: 'Microsoft.App/environments'
              }
            }
          ]
        }
      }
      {
        name: peSubnetName
        properties: {
          addressPrefix: network.pe
          // MODIFIED: disable default outbound access (private subnet)
          defaultOutboundAccess: false
          privateEndpointNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

// Output variables
output peSubnetName string = peSubnetName
output agentSubnetName string = agentSubnetName
output agentSubnetId string = '${virtualNetwork.id}/subnets/${agentSubnetName}'
output peSubnetId string = '${virtualNetwork.id}/subnets/${peSubnetName}'
output virtualNetworkName string = virtualNetwork.name
output virtualNetworkId string = virtualNetwork.id
output virtualNetworkResourceGroup string = resourceGroup().name
output virtualNetworkSubscriptionId string = subscription().subscriptionId
output vnetAddressPrefix string = network.vnet
output agentSubnetPrefix string = network.agent
output peSubnetPrefix string = network.pe
