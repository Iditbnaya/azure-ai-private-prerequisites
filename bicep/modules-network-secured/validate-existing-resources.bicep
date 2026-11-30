import { checkedResourceId } from 'deployment-functions.bicep'

@description('Resource ID of the AI Search Service.')
param aiSearchResourceId string

@description('Resource ID of the Azure Storage Account.')
param azureStorageAccountResourceId string

@description('ResourceId of Cosmos DB Account')
param azureCosmosDBAccountResourceId string

// Check if existing resources have been passed in
var storagePassedIn = azureStorageAccountResourceId != ''
var searchPassedIn = aiSearchResourceId != ''
var cosmosPassedIn = azureCosmosDBAccountResourceId != ''

var storageParts = split(checkedResourceId(azureStorageAccountResourceId, 'Microsoft.Storage/storageAccounts'), '/')
var azureStorageSubscriptionId = storagePassedIn ? storageParts[2] : subscription().subscriptionId
var azureStorageResourceGroupName = storagePassedIn ? storageParts[4] : resourceGroup().name

var acsParts = split(checkedResourceId(aiSearchResourceId, 'Microsoft.Search/searchServices'), '/')
var aiSearchServiceSubscriptionId = searchPassedIn ? acsParts[2] : subscription().subscriptionId
var aiSearchServiceResourceGroupName = searchPassedIn ? acsParts[4] : resourceGroup().name

var cosmosParts = split(checkedResourceId(azureCosmosDBAccountResourceId, 'Microsoft.DocumentDB/databaseAccounts'), '/')
var cosmosDBSubscriptionId = cosmosPassedIn ? cosmosParts[2] : subscription().subscriptionId
var cosmosDBResourceGroupName = cosmosPassedIn ? cosmosParts[4] : resourceGroup().name

// Validate AI Search
resource aiSearch 'Microsoft.Search/searchServices@2024-06-01-preview' existing = if (searchPassedIn) {
  name: last(split(aiSearchResourceId, '/'))
  scope: resourceGroup(aiSearchServiceSubscriptionId, aiSearchServiceResourceGroupName)
}

// Validate Cosmos DB Account
resource cosmosDBAccount 'Microsoft.DocumentDB/databaseAccounts@2024-12-01-preview' existing = if (cosmosPassedIn) {
  name: last(split(azureCosmosDBAccountResourceId, '/'))
  scope: resourceGroup(cosmosDBSubscriptionId, cosmosDBResourceGroupName)
}

// Validate Storage Account
resource azureStorageAccount 'Microsoft.Storage/storageAccounts@2024-01-01' existing = if (storagePassedIn) {
  name: last(split(azureStorageAccountResourceId, '/'))
  scope: resourceGroup(azureStorageSubscriptionId, azureStorageResourceGroupName)
}

// Reading properties forces ARM to verify existence instead of merely constructing IDs.
output aiSearchExists bool = searchPassedIn ? !empty(aiSearch!.properties) : false
output cosmosDBExists bool = cosmosPassedIn ? !empty(cosmosDBAccount!.properties) : false
output azureStorageExists bool = storagePassedIn ? !empty(azureStorageAccount!.properties) : false

output aiSearchServiceSubscriptionId string = aiSearchServiceSubscriptionId
output aiSearchServiceResourceGroupName string = aiSearchServiceResourceGroupName

output cosmosDBSubscriptionId string = cosmosDBSubscriptionId
output cosmosDBResourceGroupName string = cosmosDBResourceGroupName

output azureStorageSubscriptionId string = azureStorageSubscriptionId
output azureStorageResourceGroupName string = azureStorageResourceGroupName

// Adding DNS Zone Check
@description('Object mapping DNS zone names to their resource group, or empty string to indicate creation')
param existingDnsZones object = {}

@description('Subscription ID where existing private DNS zones are located. Should be resolved to current subscription if empty.')
param dnsZonesSubscriptionId string = subscription().subscriptionId

@description('List of private DNS zone names to validate')
param dnsZoneNames array = []

resource zones 'Microsoft.Network/privateDnsZones@2020-06-01' existing = [
  for zoneName in dnsZoneNames: if (!empty(existingDnsZones[zoneName])) {
    name: zoneName
    scope: resourceGroup(dnsZonesSubscriptionId, existingDnsZones[zoneName])
  }
]

// Output whether each DNS zone exists
output dnsZoneExists array = [
  for (zoneName, index) in dnsZoneNames: {
    name: zoneName
    exists: !empty(existingDnsZones[zoneName]) ? !empty(zones[index]!.properties) : false
  }
]
