targetScope = 'resourceGroup'

@description('Region for all regional resources. DNS zones use global.')
param location string

@description('Short naming prefix. Use lowercase letters and digits only.')
@minLength(1)
@maxLength(7)
param resourcePrefix string = 'ailab'

@description('Stable two-character name suffix. Change 01 to 02 if a global name is unavailable; retain it on subsequent deployments.')
@minLength(2)
@maxLength(2)
param nameSuffix string = '01'

@description('Name of the new or existing VNet. Subnets are created by the later Foundry template, not this template.')
param vnetName string = 'vnet-ai-lab-01'

@description('Reuse the VNet in the deployment resource group without modifying it. Set true for a VNet that already has subnets.')
param useExistingVnet bool = false

@description('Agent subnet name. Pass this exact name to any later Foundry deployment.')
param agentSubnetName string = 'agent-subnet'

@description('Private endpoint subnet name. Pass this exact name to any later Foundry deployment.')
param peSubnetName string = 'pe-subnet'

@description('VNet IPv4 address space.')
param vnetAddressPrefix string = '10.77.0.0/23'

@description('Agent subnet IPv4 prefix, contained in the VNet and disjoint from the PE subnet.')
param agentSubnetPrefix string = '10.77.0.0/24'

@description('Private endpoint subnet IPv4 prefix, contained in the VNet and disjoint from the agent subnet.')
param peSubnetPrefix string = '10.77.1.0/26'

@description('Globally unique Search name. The default is deterministic for the selected resource group.')
param aiSearchName string = toLower('srch-${resourcePrefix}-${uniqueString(resourceGroup().id)}-${nameSuffix}')

@description('Globally unique Storage name, lowercase letters and digits, at most 24 characters.')
param azureStorageName string = toLower('st${resourcePrefix}${uniqueString(resourceGroup().id)}${nameSuffix}')

@description('Globally unique Cosmos DB account name. The default is deterministic for the selected resource group.')
param cosmosDBName string = toLower('cosmos-${resourcePrefix}-${uniqueString(resourceGroup().id)}-${nameSuffix}')

@minValue(1)
@maxValue(12)
param searchReplicaCount int = 3
@minValue(1)
@maxValue(12)
param searchPartitionCount int = 1
@allowed(['basic', 'standard', 'standard2', 'standard3', 'storage_optimized_l1', 'storage_optimized_l2'])
param searchSkuName string = 'standard'
@allowed(['Standard_LRS', 'Standard_ZRS', 'Standard_GRS', 'Standard_RAGRS', 'Standard_GZRS', 'Standard_RAGZRS'])
param storageSkuName string = 'Standard_ZRS'
param cosmosZoneRedundant bool = false

resource newVnet 'Microsoft.Network/virtualNetworks@2024-05-01' = if (!useExistingVnet) {
  name: vnetName
  location: location
  properties: {
    addressSpace: {
      addressPrefixes: [vnetAddressPrefix]
    }
  }
}

resource existingVnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = if (useExistingVnet) {
  name: vnetName
}

var vnetId = useExistingVnet ? existingVnet.id : newVnet.id

module data 'modules-network-secured/standard-dependent-resources.bicep' = {
  name: 'data-prerequisites'
  params: {
    location: location
    aiSearchName: aiSearchName
    azureStorageName: azureStorageName
    cosmosDBName: cosmosDBName
    aiSearchResourceId: ''
    azureStorageAccountResourceId: ''
    cosmosDBResourceId: ''
    aiSearchExists: false
    azureStorageExists: false
    cosmosDBExists: false
    privateDefaults: true
    searchReplicaCount: searchReplicaCount
    searchPartitionCount: searchPartitionCount
    searchSkuName: searchSkuName
    sku: { name: storageSkuName }
    cosmosZoneRedundant: cosmosZoneRedundant
  }
}

var dnsZoneNames = [
  'privatelink.search.windows.net'
  'privatelink.blob.${environment().suffixes.storage}'
  'privatelink.documents.azure.com'
]

resource zones 'Microsoft.Network/privateDnsZones@2020-06-01' = [for zoneName in dnsZoneNames: {
  name: zoneName
  location: 'global'
}]

resource links 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = [for (zoneName, index) in dnsZoneNames: {
  parent: zones[index]
  name: '${vnetName}-link'
  location: 'global'
  properties: {
    virtualNetwork: { id: vnetId }
    registrationEnabled: false
  }
}]

output existingVnetResourceId string = vnetId
output vnetAddressPrefix string = vnetAddressPrefix
output agentSubnetPrefix string = agentSubnetPrefix
output peSubnetPrefix string = peSubnetPrefix
output aiSearchResourceId string = data.outputs.aiSearchID
output azureStorageAccountResourceId string = data.outputs.azureStorageId
output azureCosmosDBAccountResourceId string = data.outputs.cosmosDBId
output dnsZonesSubscriptionId string = subscription().subscriptionId
output agentSubnetName string = agentSubnetName
output peSubnetName string = peSubnetName

@description('Non-secret parameter values for a later, separately reviewed Foundry deployment. Subnet names must not be replaced with template defaults.')
output foundryParameters object = {
  location: location
  existingVnetResourceId: vnetId
  vnetAddressPrefix: vnetAddressPrefix
  agentSubnetName: agentSubnetName
  agentSubnetPrefix: agentSubnetPrefix
  peSubnetName: peSubnetName
  peSubnetPrefix: peSubnetPrefix
  aiSearchResourceId: data.outputs.aiSearchID
  azureStorageAccountResourceId: data.outputs.azureStorageId
  azureCosmosDBAccountResourceId: data.outputs.cosmosDBId
  dnsZonesSubscriptionId: subscription().subscriptionId
  existingDnsZones: {
    'privatelink.search.windows.net': resourceGroup().name
    'privatelink.blob.${environment().suffixes.storage}': resourceGroup().name
    'privatelink.documents.azure.com': resourceGroup().name
    'privatelink.services.ai.azure.com': ''
    'privatelink.openai.azure.com': ''
    'privatelink.cognitiveservices.azure.com': ''
  }
}
