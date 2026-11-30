# Repository instructions

## Working on this repository

- Read `README.md` before changing deployment behavior; it is the source of truth
  for the two-stage contract and operational acceptance checks.
- Keep changes focused. Follow the surrounding Bicep style and reuse the shared
  modules rather than introducing a parallel deployment path.
- For parameter, output or default changes, check both entry points, their
  `.bicepparam` examples, affected modules and the README handoff documentation.
  Update all affected consumers together.
- Edit Bicep sources, not generated ARM JSON. Regenerate affected portal artifacts
  using the commands below; avoid unrelated generated-file changes.
- For Bicep changes, lint and compile both entry points and check affected example
  parameter files. Documentation-only changes need path and consistency checks,
  not an Azure deployment.
- Report changed files, checks run and any validation not performed. Distinguish
  local compilation from Azure validation and runtime acceptance.
- Do not deploy, publish, push commits or delete resources unless explicitly
  requested and approved under the deployment safeguards below.

## Architecture

This repository packages a two-stage, resource-group-scoped private Azure AI
Foundry deployment adapted from Microsoft Foundry's network-secured standard
agent sample (Template 15). `README.md` defines the deployment contract,
output-to-input handoff, repeatability requirements, and production acceptance
checks.

- Stage 1, `bicep/prerequisites.bicep`, creates or references a VNet, creates
  or reuses Search/Storage/Cosmos DB through `standard-dependent-resources.bicep`,
  creates explicit agent/PE subnets, and creates or reuses data-service private
  DNS zones with VNet links. AI DNS zones are optional; private endpoints belong
  to Stage 2.
- Stage 2, `bicep/main.bicep`, orchestrates network creation/reuse, a new Foundry
  account and model, data-service creation/reuse, private endpoints/DNS, a project
  with AAD connections, project capability host, and managed-identity roles.
  Both entry points share `bicep/modules-network-secured`; changes to shared data
  defaults affect both stages.
- Preserve Stage 2's dependency ordering: private endpoints/DNS precede project
  creation; account-level Storage/Cosmos/Search role assignments precede the
  project capability host; workspace-specific Blob and Cosmos role assignments
  follow it. `format-project-workspace-id.bicep` converts the project's internal
  ID to the GUID format consumed by those role modules.
- `network-agent-vnet.bicep` selects new or existing VNet modules and exposes
  uniform outputs. `private-endpoint-and-dns.bicep` is the endpoint/DNS module
  wired into Stage 2. Both stages use `private-dns-zones.bicep` for new/reused
  zone links and `deployment-functions.bicep` for explicit-name/CIDR/ID validation.

## Build and validation commands

Run these PowerShell commands from the repository root with Azure CLI and Bicep
available:

```powershell
# Lint both entry points.
az bicep lint --file .\bicep\prerequisites.bicep
az bicep lint --file .\bicep\main.bicep

# Compile without modifying the checked-in portal artifacts.
az bicep build --file .\bicep\prerequisites.bicep --stdout > $null
az bicep build --file .\bicep\main.bicep --stdout > $null

# Focused check for a single changed module; substitute its path.
az bicep lint --file .\bicep\modules-network-secured\subnet.bicep
az bicep build --file .\bicep\modules-network-secured\subnet.bicep --stdout > $null

# Regenerate the published artifacts after Bicep changes.
az bicep build --file .\bicep\prerequisites.bicep --outfile .\bicep\prerequisites.json
az bicep build --file .\bicep\main.bicep --outfile .\bicep\azuredeploy.json

# Compile environment parameter examples and run offline regression tests.
az bicep build-params --file .\bicep\prerequisites.prod.bicepparam --stdout > $null
az bicep build-params --file .\bicep\main.prod.bicepparam --stdout > $null
python -m unittest discover -s .\tests -v
python -m unittest discover -s .\tests -k network_validation -v
```

For authorized Azure-side validation, set `$subscription`, `$resourceGroup`,
`$location`, and `$parameters` to reviewed values and a private parameter file:

```powershell
az deployment group validate --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\prerequisites.bicep --parameters $parameters --parameters location=$location
az deployment group what-if --subscription $subscription --resource-group $resourceGroup --template-file .\bicep\prerequisites.bicep --parameters $parameters --parameters location=$location
```

For Stage 2, substitute `.\bicep\main.bicep`, its private parameter file, and
the intended Foundry subscription/RG. Lint/build are local checks, not evidence
of regional availability or successful deployment. Runtime acceptance requires
the README's private DNS, endpoint approval, managed-identity data-access, and
unauthorized/public-access checks from actual private clients.

## Deployment and source conventions

- Treat Bicep as source and `prerequisites.json`/`azuredeploy.json` as generated
  portal artifacts. Keep the relevant JSON synchronized whenever its entry point
  or referenced modules change. Portal buttons load the public repository's
  published `main` revision, not the local checkout.
- Both entry points must expose exactly the eight outputs listed in README.
  Keep names/types consistent with downstream parameters. Subnet names, DNS zone
  IDs/link names and location stay in reviewed private configuration, not extra
  outputs. Stage 2 examples contain neutral ID placeholders requiring replacement.
- Existing data-service/VNet inputs are full ARM IDs. Preserve their parsed
  subscription/RG scopes across network, endpoint, connection, and role modules;
  do not substitute the Foundry deployment RG. Empty IDs select new resources.
  Reused data resources are referenced, not automatically hardened.
- `existingDnsZoneResourceIds` maps zone FQDNs to full ARM IDs; legacy
  `existingDnsZones` maps them to **RG names**. Both must agree if supplied.
  All zones share `dnsZonesSubscriptionId`; new zones use the existing RG named
  by `dnsZoneResourceGroupName`. Both new and reused zones get VNet links.
  `dnsZoneLinkName` selects the common VNet-link name; `dnsZoneLinkNames` supplies
  per-zone names. Preserve exact existing link names during migration.
  Storage DNS uses `environment().suffixes.storage`.
- Preserve exact subnet names as well as CIDRs. Existing-VNet reuse finds subnets
  by name and preserves selected writable properties through `subnet.bicep`;
  retain that allowlist/merge behavior for independently managed NSGs, routes,
  and endpoints. After Stage 2 creates subnets, Stage 1 reruns must use
  `useExistingVnet = true`.
- Both Stage 2 subnets disable default outbound access, even when
  `firewallPrivateIp` is empty. The agent subnet delegates to
  `Microsoft.App/environments`. A nonempty firewall IP adds an agent-subnet
  default route to an existing firewall; it does not deploy the firewall.
  An empty value does not provide internet egress.
- Preserve disabled public access and secure default auth/bypass settings.
  Search/Storage/Cosmos exceptions are explicit policy parameters; do not change
  their baseline or AAD project connections as a portal workaround.
- Resource names are explicit user inputs, not generated from naming tokens.
  Do not restore Naming Mode, Region Code, Instance or prefix/suffix/timestamp
  fields. Names pass through unchanged; reject missing names for new resources,
  but take reused names from their full ARM IDs. Keep names stable on reruns.
  Workload/environment/region tags do not control names; required tags override
  extra policy tags. Internal deployment IDs and role-assignment GUIDs remain
  generated. Legacy role-assignment IDs require a reviewed migration.
- Environment-specific `.bicepparam` copies stay beside their source so `using`
  resolves. Verify exclusion with `git check-ignore` before inserting real
  values: `*.local.bicepparam` and `*.local.parameters.json` are ignored.
  Keep actual environment IDs, endpoints, credentials, and deployment evidence
  out of this public repository.
- Deployment requires explicit target scopes and approved what-if. Use only
  Incremental mode; stop on unexpected deletes/replacements, network/scope
  changes, or public/key-auth enablement. Publication and cleanup require
  separate approval; never delete shared prerequisites while Stage 2 uses them.
