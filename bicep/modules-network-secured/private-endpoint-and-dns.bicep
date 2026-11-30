param location string
param aiAccountName string
param aiSearchName string
param storageName string
param cosmosDBName string
param vnetName string
param peSubnetName string
param vnetResourceGroupName string = resourceGroup().name
param vnetSubscriptionId string = subscription().subscriptionId
param storageAccountResourceGroupName string = resourceGroup().name
param storageAccountSubscriptionId string = subscription().subscriptionId
param aiSearchSubscriptionId string = subscription().subscriptionId
param aiSearchResourceGroupName string = resourceGroup().name
param cosmosDBSubscriptionId string = subscription().subscriptionId
param cosmosDBResourceGroupName string = resourceGroup().name
param existingDnsZones object = {}
param existingDnsZoneResourceIds object = {}
param dnsZoneLinkName string
param dnsZoneLinkNames object = {}
param dnsZoneNames array = []
param dnsZonesSubscriptionId string
param dnsZoneResourceGroupName string = resourceGroup().name
param aiAccountPrivateEndpointName string
param aiSearchPrivateEndpointName string
param storagePrivateEndpointName string
param cosmosDBPrivateEndpointName string
param tags object = {}

resource aiAccount 'Microsoft.CognitiveServices/accounts@2023-05-01' existing = {
  name: aiAccountName
}
resource aiSearch 'Microsoft.Search/searchServices@2023-11-01' existing = {
  name: aiSearchName
  scope: resourceGroup(aiSearchSubscriptionId, aiSearchResourceGroupName)
}
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageName
  scope: resourceGroup(storageAccountSubscriptionId, storageAccountResourceGroupName)
}
resource cosmosDBAccount 'Microsoft.DocumentDB/databaseAccounts@2024-11-15' existing = {
  name: cosmosDBName
  scope: resourceGroup(cosmosDBSubscriptionId, cosmosDBResourceGroupName)
}
resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: vnetName
  scope: resourceGroup(vnetSubscriptionId, vnetResourceGroupName)
}
resource peSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = {
  parent: vnet
  name: peSubnetName
}

resource aiAccountPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: aiAccountPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: { id: peSubnet.id }
    privateLinkServiceConnections: [
      {
        name: '${aiAccountName}-private-link-service-connection'
        properties: { privateLinkServiceId: aiAccount.id, groupIds: ['account'] }
      }
    ]
  }
}
resource aiSearchPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: aiSearchPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: { id: peSubnet.id }
    privateLinkServiceConnections: [
      {
        name: '${aiSearchName}-private-link-service-connection'
        properties: { privateLinkServiceId: aiSearch.id, groupIds: ['searchService'] }
      }
    ]
  }
}
resource storagePrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: storagePrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: { id: peSubnet.id }
    privateLinkServiceConnections: [
      {
        name: '${storageName}-private-link-service-connection'
        properties: { privateLinkServiceId: storageAccount.id, groupIds: ['blob'] }
      }
    ]
  }
}
resource cosmosDBPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: cosmosDBPrivateEndpointName
  location: location
  tags: tags
  properties: {
    subnet: { id: peSubnet.id }
    privateLinkServiceConnections: [
      {
        name: '${cosmosDBName}-private-link-service-connection'
        properties: { privateLinkServiceId: cosmosDBAccount.id, groupIds: ['Sql'] }
      }
    ]
  }
}

var requiredZones = [
  'privatelink.services.ai.azure.com'
  'privatelink.openai.azure.com'
  'privatelink.cognitiveservices.azure.com'
  'privatelink.search.windows.net'
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.documents.azure.com'
]
module dns 'private-dns-zones.bicep' = {
  name: 'dns-${uniqueString(vnet.id, aiAccountName)}'
  params: {
    zoneNames: union(requiredZones, dnsZoneNames)
    vnetId: vnet.id
    dnsZonesSubscriptionId: dnsZonesSubscriptionId
    dnsZoneResourceGroupName: dnsZoneResourceGroupName
    existingDnsZoneResourceIds: existingDnsZoneResourceIds
    existingDnsZones: existingDnsZones
    dnsZoneLinkName: dnsZoneLinkName
    dnsZoneLinkNames: dnsZoneLinkNames
    tags: tags
  }
}

resource aiServicesDnsGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: aiAccountPrivateEndpoint
  name: '${aiAccountName}-dns-group'
  properties: {
    privateDnsZoneConfigs: [
      { name: 'aiservices', properties: { privateDnsZoneId: dns.outputs.ids[0] } }
      { name: 'openai', properties: { privateDnsZoneId: dns.outputs.ids[1] } }
      { name: 'cognitiveservices', properties: { privateDnsZoneId: dns.outputs.ids[2] } }
    ]
  }
}
resource aiSearchDnsGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: aiSearchPrivateEndpoint
  name: '${aiSearchName}-dns-group'
  properties: {
    privateDnsZoneConfigs: [{ name: 'search', properties: { privateDnsZoneId: dns.outputs.ids[3] } }]
  }
}
resource storageDnsGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: storagePrivateEndpoint
  name: '${storageName}-dns-group'
  properties: {
    privateDnsZoneConfigs: [{ name: 'blob', properties: { privateDnsZoneId: dns.outputs.ids[4] } }]
  }
}
resource cosmosDBDnsGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = {
  parent: cosmosDBPrivateEndpoint
  name: '${cosmosDBName}-dns-group'
  properties: {
    privateDnsZoneConfigs: [{ name: 'cosmos', properties: { privateDnsZoneId: dns.outputs.ids[5] } }]
  }
}
