param zoneName string
param useExistingZone bool
param vnetId string
param linkName string
param tags object = {}

resource newZone 'Microsoft.Network/privateDnsZones@2020-06-01' = if (!useExistingZone) {
  name: zoneName
  location: 'global'
  tags: tags
}

resource zone 'Microsoft.Network/privateDnsZones@2020-06-01' existing = {
  name: zoneName
}

resource link 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  parent: zone
  name: linkName
  location: 'global'
  tags: tags
  properties: {
    virtualNetwork: { id: vnetId }
    registrationEnabled: false
  }
  dependsOn: [
    newZone
  ]
}

output zoneId string = zone.id
