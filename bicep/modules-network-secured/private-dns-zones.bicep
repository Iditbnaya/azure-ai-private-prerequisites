import { checkedNetworkName, dnsZoneId } from 'deployment-functions.bicep'

param zoneNames array
param vnetId string
param dnsZonesSubscriptionId string
param dnsZoneResourceGroupName string = resourceGroup().name
param existingDnsZoneResourceIds object = {}
param existingDnsZones object = {}
param dnsZoneLinkName string
param dnsZoneLinkNames object = {}
param tags object = {}

var zoneIds = [
  for zoneName in zoneNames: dnsZoneId(
    zoneName,
    existingDnsZoneResourceIds[?zoneName] ?? '',
    existingDnsZones[?zoneName] ?? '',
    dnsZonesSubscriptionId,
    dnsZoneResourceGroupName
  )
]

module zones 'private-dns-zone.bicep' = [
  for (zoneName, i) in zoneNames: {
    name: 'dns-${uniqueString(zoneIds[i], vnetId)}'
    scope: resourceGroup(split(zoneIds[i], '/')[2], split(zoneIds[i], '/')[4])
    params: {
      zoneName: zoneName
      useExistingZone: !empty(existingDnsZoneResourceIds[?zoneName] ?? '') || !empty(existingDnsZones[?zoneName] ?? '')
      vnetId: vnetId
      linkName: checkedNetworkName(
        dnsZoneLinkNames[?zoneName] ?? dnsZoneLinkName,
        'dnsZoneLinkName (${zoneName})',
        1,
        80
      )
      tags: tags
    }
  }
]

output ids array = [for (zoneName, i) in zoneNames: zones[i].outputs.zoneId]
