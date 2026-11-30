import { checkedNetwork, overlapsCidr } from 'deployment-functions.bicep'

@description('The name of the existing virtual network')
param vnetName string

@description('Region of the existing VNet, supplied explicitly by the orchestrator.')
param location string = resourceGroup().location
param tags object = {}
param vnetAddressPrefix string

@description('Subscription ID of virtual network')
param vnetSubscriptionId string = subscription().subscriptionId

@description('Resource Group name of the existing VNet')
param vnetResourceGroupName string = resourceGroup().name

@description('The name of Agents Subnet')
param agentSubnetName string = 'agent-subnet'

@description('The name of Private Endpoint subnet')
param peSubnetName string = 'pe-subnet'

@description('Address prefix for the agent subnet')
param agentSubnetPrefix string

@description('Address prefix for the private endpoint subnet')
param peSubnetPrefix string

// ===== NEW: Firewall / UDR parameters =====
@description('Private IP of the Azure Firewall to route all traffic through. Leave empty to skip UDR creation.')
param firewallPrivateIp string = ''
param routeTableName string = ''

// Get the address space
var network = checkedNetwork(vnetAddressPrefix, agentSubnetPrefix, peSubnetPrefix)
var checkedLocation = toLower(existingVNet.location) == toLower(location) && contains(
    existingVNet.properties.addressSpace.addressPrefixes,
    network.vnet
  )
  ? location
  : fail('Existing VNet region and address space must match the reviewed parameters.')

var existingAgentSubnets = filter(existingVNet.properties.subnets, subnet => subnet.name == agentSubnetName)
var existingPeSubnets = filter(existingVNet.properties.subnets, subnet => subnet.name == peSubnetName)
var agentExists = !empty(existingAgentSubnets)
var peExists = !empty(existingPeSubnets)
var otherSubnets = filter(
  existingVNet.properties.subnets,
  subnet => subnet.name != agentSubnetName && subnet.name != peSubnetName
)
var otherPrefixes = flatten(map(
  otherSubnets,
  subnet => subnet.properties.?addressPrefixes ?? [subnet.properties.?addressPrefix]
))
var conflicts = filter(
  otherPrefixes,
  prefix => !contains(prefix, ':') && (overlapsCidr(prefix, network.agent) || overlapsCidr(prefix, network.pe))
)
var agentPrefixMatches = agentExists ? (existingAgentSubnets[0].properties.?addressPrefix ?? '') == network.agent : true
var pePrefixMatches = peExists ? (existingPeSubnets[0].properties.?addressPrefix ?? '') == network.pe : true
var agentSubnetSpaces = agentPrefixMatches && empty(conflicts) && !empty(checkedLocation)
  ? network.agent
  : fail('Agent subnet CIDR differs from the existing exact-name subnet or overlaps another subnet.')
var peSubnetSpaces = pePrefixMatches && empty(conflicts) && !empty(checkedLocation)
  ? network.pe
  : fail('PE subnet CIDR differs from the existing exact-name subnet or overlaps another subnet.')

// Reference the existing virtual network
resource existingVNet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: vnetName
  scope: resourceGroup(vnetSubscriptionId, vnetResourceGroupName)
}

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

// Create the agent subnet with UDR + private subnet
module agentSubnet 'subnet.bicep' = {
  name: 'agent-subnet-${uniqueString(existingVNet.id, agentSubnetName)}'
  scope: resourceGroup(vnetSubscriptionId, vnetResourceGroupName)
  params: {
    vnetName: vnetName
    subnetName: agentSubnetName
    addressPrefix: agentSubnetSpaces
    existingProperties: agentExists ? existingAgentSubnets[0].properties : {}
    defaultOutboundAccess: false
    routeTableId: !empty(firewallPrivateIp) ? routeTable.id : ''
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

// Create the private endpoint subnet (private, no UDR needed)
module peSubnet 'subnet.bicep' = {
  name: 'pe-subnet-${uniqueString(existingVNet.id, peSubnetName)}'
  scope: resourceGroup(vnetSubscriptionId, vnetResourceGroupName)
  params: {
    vnetName: vnetName
    subnetName: peSubnetName
    addressPrefix: peSubnetSpaces
    existingProperties: peExists ? existingPeSubnets[0].properties : {}
    defaultOutboundAccess: false
    delegations: []
    privateEndpointNetworkPolicies: 'Disabled'
  }
}

// Output variables
output peSubnetName string = peSubnetName
output agentSubnetName string = agentSubnetName
output agentSubnetId string = '${existingVNet.id}/subnets/${agentSubnetName}'
output peSubnetId string = '${existingVNet.id}/subnets/${peSubnetName}'
output virtualNetworkName string = existingVNet.name
output virtualNetworkId string = existingVNet.id
output virtualNetworkResourceGroup string = vnetResourceGroupName
output virtualNetworkSubscriptionId string = vnetSubscriptionId
output vnetAddressPrefix string = !empty(checkedLocation) ? network.vnet : fail('Existing VNet location is required.')
output agentSubnetPrefix string = agentSubnetSpaces
output peSubnetPrefix string = peSubnetSpaces
