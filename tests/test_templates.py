import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from uuid import UUID


ROOT = Path(__file__).resolve().parents[1]
BICEP = ROOT / "bicep"
OUTPUTS = {
    "existingVnetResourceId",
    "vnetAddressPrefix",
    "agentSubnetPrefix",
    "peSubnetPrefix",
    "aiSearchResourceId",
    "azureStorageAccountResourceId",
    "azureCosmosDBAccountResourceId",
    "dnsZonesSubscriptionId",
}


def bicep_cli():
    executable = shutil.which("bicep")
    if executable:
        return executable
    config = Path(os.environ.get("AZURE_CONFIG_DIR", Path.home() / ".azure"))
    executable = config / "bin" / ("bicep.exe" if os.name == "nt" else "bicep")
    if not executable.is_file():
        raise RuntimeError("Install Bicep CLI or run 'az bicep install' first.")
    return str(executable)


def run_bicep(*args):
    return subprocess.run(
        [bicep_cli(), *map(str, args)],
        capture_output=True,
        text=True,
        check=False,
        cwd=ROOT,
        timeout=120,
    )


def nested_template(template, name):
    resources = template["resources"]
    if isinstance(resources, list):
        deployments = [r for r in resources if r["type"] == "Microsoft.Resources/deployments"]
        deployment = deployments[0] if len(deployments) == 1 else next(r for r in deployments if r["name"] == name)
    else:
        deployment = resources[name]
    return deployment["properties"]["template"]


def parameter_value(result):
    return json.loads(json.loads(result.stdout)["parametersJson"])["parameters"]["result"]["value"]


class TemplateTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.templates = {}
        for name in ("prerequisites", "main"):
            result = run_bicep("build", BICEP / f"{name}.bicep", "--stdout")
            if result.returncode:
                raise AssertionError(result.stderr)
            cls.templates[name] = json.loads(result.stdout)

    def evaluate(self, expression):
        with tempfile.TemporaryDirectory(prefix=".test-", dir=BICEP) as folder:
            path = Path(folder) / "case.bicepparam"
            path.write_text(
                "using none\n"
                "import { checkedNetwork, namingStem, dnsZoneId, checkedResourceId } "
                "from '../modules-network-secured/deployment-functions.bicep'\n"
                f"param result = {expression}\n",
                encoding="utf-8",
            )
            return run_bicep("build-params", path, "--stdout")

    def snapshot(self, overrides="", example="prerequisites.prod.bicepparam"):
        with tempfile.TemporaryDirectory(prefix=".test-", dir=BICEP) as folder:
            path = Path(folder) / "case.bicepparam"
            path.write_text(
                f"using '../prerequisites.bicep'\nextends '../{example}'\n{overrides}\n",
                encoding="utf-8",
            )
            result = run_bicep(
                "snapshot", path,
                "--subscription-id", str(UUID(int=0)),
                "--tenant-id", str(UUID(int=0)),
                "--resource-group", "rg-offline",
                "--location", "swedencentral",
                "--deployment-name", "offline-check",
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            snapshot = json.loads(path.with_suffix(".snapshot.json").read_text(encoding="utf-8"))
            self.assertEqual(snapshot["diagnostics"], [])
            return snapshot

    def test_network_validation(self):
        result = self.evaluate("checkedNetwork('10.77.0.0/23', '10.77.0.0/24', '10.77.1.0/26')")
        self.assertEqual(result.returncode, 0, result.stderr)
        value = parameter_value(result)
        self.assertEqual(value["agent"], "10.77.0.0/24")
        for vnet, agent, pe in (
            ("10.77.0.0/23", "10.77.0.0/24", "10.77.0.64/26"),
            ("10.77.0.0/23", "10.78.0.0/24", "10.77.1.0/26"),
            ("10.77.0.0/23", "10.77.0.1/24", "10.77.1.0/26"),
            ("10.77.0.0/23", "10.77.0.0/28", "10.77.1.0/26"),
            ("fd00::/48", "fd00::/64", "fd00:0:0:1::/64"),
        ):
            with self.subTest(agent=agent, pe=pe):
                result = self.evaluate(f"checkedNetwork('{vnet}', '{agent}', '{pe}')")
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("Error", result.stderr)

    def test_dns_scope_and_mapping_validation(self):
        zone = "privatelink.search.windows.net"
        zone_id = f"/subscriptions/<subscriptionId>/resourceGroups/<dnsResourceGroup>/providers/Microsoft.Network/privateDnsZones/{zone}"
        result = self.evaluate(f"dnsZoneId('{zone}', '{zone_id}', '', '<subscriptionId>', '<resourceGroup>')")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(parameter_value(result), zone_id)
        for zone_name, subscription, legacy_rg in (
            ("privatelink.documents.azure.com", "<subscriptionId>", ""),
            (zone, "<differentSubscription>", ""),
            (zone, "<subscriptionId>", "<differentResourceGroup>"),
        ):
            with self.subTest(zone=zone_name, subscription=subscription):
                result = self.evaluate(
                    f"dnsZoneId('{zone_name}', '{zone_id}', '{legacy_rg}', '{subscription}', '<resourceGroup>')"
                )
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("DNS zone ID must match", result.stderr)

    def test_normalized_names_and_invalid_ids(self):
        result = self.evaluate("namingStem(' AI ', 'prod', 'SWC', '01')")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(parameter_value(result), "ai-prod-swc-01")
        for expression in (
            "namingStem('bad-name', 'prod', 'swc', '01')",
            "checkedResourceId('not-an-arm-id', 'Microsoft.Network/virtualNetworks')",
        ):
            with self.subTest(expression=expression):
                result = self.evaluate(expression)
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("Error", result.stderr)

    def test_exact_outputs_and_private_subnets(self):
        for name, template in self.templates.items():
            with self.subTest(stage=name):
                self.assertEqual(set(template["outputs"]), OUTPUTS)
                network = nested_template(nested_template(template, "vnet"), "vnet-deployment")
                subnets = network["resources"]["virtualNetwork"]["properties"]["subnets"]
                self.assertEqual(len(subnets), 2)
                self.assertEqual(
                    subnets[0]["properties"]["delegations"][0]["properties"]["serviceName"],
                    "Microsoft.App/environments",
                )
                self.assertTrue(all(not s["properties"]["defaultOutboundAccess"] for s in subnets))
                self.assertEqual(subnets[1]["properties"]["privateEndpointNetworkPolicies"], "Disabled")

    def test_shared_baseline_and_dns_links(self):
        for name, template in self.templates.items():
            with self.subTest(stage=name):
                data = nested_template(template, "data" if name == "prerequisites" else "aiDependencies")
                resources = data["resources"]
                self.assertEqual(resources["storage"]["properties"]["publicNetworkAccess"], "Disabled")
                self.assertFalse(resources["storage"]["properties"]["allowBlobPublicAccess"])
                self.assertEqual(resources["cosmosDB"]["properties"]["minimalTlsVersion"], "Tls12")
                self.assertEqual(resources["cosmosDB"]["properties"]["backupPolicy"]["type"], "Periodic")
                self.assertTrue(data["parameters"]["searchDisableLocalAuth"]["defaultValue"].startswith("["))
                self.assertFalse(data["parameters"]["storageAllowSharedKeyAccess"]["defaultValue"])
                self.assertEqual(data["parameters"]["cosmosDisableLocalAuth"]["defaultValue"], True)
                dns = nested_template(
                    template if name == "prerequisites" else nested_template(template, "privateEndpointAndDNS"),
                    "dns",
                )
                zone = nested_template(dns, "zones")
                link = next(r for r in zone["resources"] if r["type"] == "Microsoft.Network/privateDnsZones/virtualNetworkLinks")
                self.assertNotIn("condition", link)
                self.assertFalse(link["properties"]["registrationEnabled"])

    def test_examples_compile(self):
        examples = (p for p in BICEP.glob("*.bicepparam") if not p.name.endswith(".local.bicepparam"))
        for path in sorted(examples):
            with self.subTest(example=path.name):
                result = run_bicep("build-params", path, "--stdout")
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_portal_region_choices_and_name_fields(self):
        regions = self.templates["prerequisites"]["parameters"]["location"]["allowedValues"]
        self.assertGreater(len(regions), 1)
        template = self.templates["main"]
        self.assertEqual(template["parameters"]["location"]["allowedValues"], regions)
        for field, module, resolved in (
            ("accountName", "aiAccount", "resolvedAccountName"),
            ("projectName", "aiProject", "resolvedProjectName"),
        ):
            with self.subTest(field=field):
                self.assertNotIn(f"{field}Override", template["parameters"])
                parameter = template["parameters"][field]
                self.assertEqual(parameter["defaultValue"], "")
                self.assertIn("Leave blank", parameter["metadata"]["description"])
                self.assertIn(f"parameters('{field}')", template["variables"][resolved])
                deployment = template["resources"][module]
                self.assertEqual(
                    deployment["properties"]["parameters"][field]["value"],
                    f"[variables('{resolved}')]",
                )
                self.assertIn(f"variables('{resolved}')", deployment["name"])

    def test_resolved_handoff_and_reused_dns_scope(self):
        zone = "privatelink.search.windows.net"
        dns_subscription = str(UUID(int=1))
        dns_rg = "rg-dns-offline"
        zone_id = f"/subscriptions/{dns_subscription}/resourceGroups/{dns_rg}/providers/Microsoft.Network/privateDnsZones/{zone}"
        snapshot = self.snapshot(
            f"param dnsZonesSubscriptionId = '{dns_subscription}'\n"
            f"param dnsZoneResourceGroupName = '{dns_rg}'\n"
            f"param existingDnsZoneResourceIds = {{ '{zone}': '{zone_id}' }}\n"
            f"param dnsZoneLinkNames = {{ '{zone}': 'existing-link' }}\n"
            "param searchDisableLocalAuth = false\n"
            "param searchSemanticSearch = 'standard'\n"
            "param storageAllowSharedKeyAccess = true\n"
            "param storageNetworkAclBypass = 'Logging, Metrics'\n"
            "param cosmosDisableLocalAuth = false\n"
            "param cosmosZoneRedundant = true\n"
            "param cosmosBackupRetentionInHours = 48\n"
            "param cosmosBackupStorageRedundancy = 'Local'"
        )
        outputs = snapshot["outputs"]
        self.assertEqual(set(outputs), OUTPUTS)
        self.assertEqual(outputs["dnsZonesSubscriptionId"], dns_subscription)
        self.assertEqual(outputs["vnetAddressPrefix"], "10.77.0.0/23")
        for key, resource_type in (
            ("existingVnetResourceId", "Microsoft.Network/virtualNetworks"),
            ("aiSearchResourceId", "Microsoft.Search/searchServices"),
            ("azureStorageAccountResourceId", "Microsoft.Storage/storageAccounts"),
            ("azureCosmosDBAccountResourceId", "Microsoft.DocumentDB/databaseAccounts"),
        ):
            self.assertTrue(outputs[key].startswith(f"/subscriptions/{UUID(int=0)}/resourceGroups/rg-offline/"))
            self.assertIn(f"/providers/{resource_type}/", outputs[key])
            self.assertFalse(outputs[key].startswith("["))
        resources = snapshot["predictedResources"]
        self.assertFalse(any(r["id"] == zone_id for r in resources))
        link = next(r for r in resources if r["id"] == f"{zone_id}/virtualNetworkLinks/existing-link")
        self.assertEqual(link["properties"]["virtualNetwork"]["id"], outputs["existingVnetResourceId"])
        self.assertFalse(link["properties"]["registrationEnabled"])
        search = next(r for r in resources if r["type"] == "Microsoft.Search/searchServices")
        self.assertFalse(search["properties"]["disableLocalAuth"])
        self.assertEqual(search["properties"]["semanticSearch"], "standard")
        self.assertEqual(search["properties"]["authOptions"]["aadOrApiKey"]["aadAuthFailureMode"], "http401WithBearerChallenge")
        self.assertEqual(search["properties"]["publicNetworkAccess"], "disabled")
        storage = next(r for r in resources if r["type"] == "Microsoft.Storage/storageAccounts")
        self.assertTrue(storage["properties"]["allowSharedKeyAccess"])
        self.assertEqual(storage["properties"]["networkAcls"]["bypass"], "Logging, Metrics")
        self.assertEqual(storage["properties"]["publicNetworkAccess"], "Disabled")
        cosmos = next(r for r in resources if r["type"] == "Microsoft.DocumentDB/databaseAccounts")
        self.assertFalse(cosmos["properties"]["disableLocalAuth"])
        self.assertTrue(cosmos["properties"]["locations"][0]["isZoneRedundant"])
        backup = cosmos["properties"]["backupPolicy"]["periodicModeProperties"]
        self.assertEqual(backup["backupRetentionIntervalInHours"], 48)
        self.assertEqual(backup["backupStorageRedundancy"], "Local")

    def test_portal_artifacts_match_sources(self):
        for name, artifact in (("prerequisites", "prerequisites.json"), ("main", "azuredeploy.json")):
            with self.subTest(stage=name):
                self.assertEqual(self.templates[name], json.loads((BICEP / artifact).read_text(encoding="utf-8")))


if __name__ == "__main__":
    unittest.main()
