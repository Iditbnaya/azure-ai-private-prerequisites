@description('Name of the virtual network')
param vnetName string

@description('Name of the subnet')
param subnetName string

@description('Address prefix for the subnet')
param addressPrefix string

@description('Array of subnet delegations')
param delegations array = []

@description('Optional: Route Table resource ID to attach to the subnet')
param routeTableId string = ''

@description('Disable default outbound access for the subnet (private subnet)')
param defaultOutboundAccess bool = false

@description('Properties of an existing exact-name subnet. Preserve independently managed NSGs, endpoints, routes and other settings.')
param existingProperties object = {}
@allowed(['Enabled', 'Disabled'])
param privateEndpointNetworkPolicies string = existingProperties.?privateEndpointNetworkPolicies ?? 'Disabled'

var writablePropertyNames = [
  'addressPrefix'
  'addressPrefixes'
  'applicationGatewayIPConfigurations'
  'delegations'
  'defaultOutboundAccess'
  'ipAllocations'
  'natGateway'
  'networkSecurityGroup'
  'privateEndpointNetworkPolicies'
  'privateLinkServiceNetworkPolicies'
  'routeTable'
  'serviceEndpointPolicies'
  'serviceEndpoints'
  'sharingScope'
]
var preservedProperties = toObject(
  filter(items(existingProperties), property => contains(writablePropertyNames, property.key)),
  property => property.key,
  property => property.value
)

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  name: '${vnetName}/${subnetName}'
  properties: union(
    preservedProperties,
    {
      addressPrefix: addressPrefix
      delegations: delegations
      defaultOutboundAccess: defaultOutboundAccess
      privateEndpointNetworkPolicies: privateEndpointNetworkPolicies
    },
    !empty(routeTableId) ? { routeTable: { id: routeTableId } } : {}
  )
}

output subnetId string = subnet.id
output subnetName string = subnetName
