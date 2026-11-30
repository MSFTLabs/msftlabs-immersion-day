# MSFTLabs Immersion Day

Deploy from GitHub Codespaces or a local VS Code Dev Container using Bash or PowerShell 7. Run commands from the repository root. Deployment and image builds incur Azure charges.

Open Lab Desktops: [client.wvd.microsoft.com/arm/webclient/index.html](https://client.wvd.microsoft.com/arm/webclient/index.html.)

And open your Desktop

![1795875944856](image/README/1795875944856.png)

### Download lab-user credentials

After the prerequisites and image build, run [Deploy lab (AVD hosts, lab users and TAPs)](.github/workflows/phase2-deploylab.yml). After a successful apply, it saves `LabUsers.csv` in the same storage account and `infra` container as the OpenTofu state, at `credentials/<deploymentName>/LabUsers.csv`. The workflow re-exports the retained Key Vault records even on a no-change apply, without renewing TAPs, and overwrites that blob with the current CSV.

The workflow run summary includes the storage location and a ready-to-use download command. After `az login`, download locally with an identity that has blob read access:

```powershell
az storage blob download --account-name '<state-storage-account>' --container-name infra --name 'credentials/<deploymentName>/LabUsers.csv' --file .\LabUsers.csv --auth-mode login --overwrite true --output none
```



---



## Local Environment Requirements to deploy

1. In GitHub, select **Code > Codespaces > Create codespace**, or open the cloned repository in VS Code and select **Dev Containers: Reopen in Container** (requires Docker and the Dev Containers extension).
2. Wait for container setup to install Azure CLI, OpenTofu, Packer, PowerShell 7 and `jq`.
3. Open a Bash or PowerShell 7 terminal and verify the tools:

```text
az version
tofu version
packer version
pwsh --version
```

Use the same deployment name and Azure backend for Actions and local runs. Initialize it after signing in as shown below. State and saved plans contain secrets and must not be committed.

### Set MYIP

Restrict access to the temporary Packer VM to the container's public outbound IPv4 address.

**Bash:**

```bash
export MYIP="$(curl -4 --fail --silent --show-error https://api.ipify.org)"
export PKR_VAR_allowed_inbound_ip_addresses="[\"${MYIP}/32\"]"
printf 'Build access: %s/32\n' "$MYIP"
```

**PowerShell 7:**

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$env:MYIP = (curl -4 --fail --silent --show-error https://api.ipify.org).Trim()
$env:PKR_VAR_allowed_inbound_ip_addresses = '["' + $env:MYIP + '/32"]'
Write-Host "Build access: $env:MYIP/32"
```

Recalculate these variables if the outbound IP changes. Keep them in the terminal where you run Packer.

### Log In with the Service Principal

Supply `ARM_CLIENT_ID`, `ARM_CLIENT_SECRET`, `ARM_TENANT_ID` and `ARM_SUBSCRIPTION_ID` through Codespaces secrets or your approved local environment/secret manager. Never put the client secret in tracked files. The SPN must already have Azure resource/RBAC permissions, required Microsoft Graph application permissions with admin consent for lab users/TAPs, and registered Azure resource providers.

**Bash:**

```bash
az login --service-principal \
  --username "$ARM_CLIENT_ID" \
  --password "$ARM_CLIENT_SECRET" \
  --tenant "$ARM_TENANT_ID" --output none
az account set --subscription "$ARM_SUBSCRIPTION_ID"
az account show --query '{subscription:id,tenant:tenantId,identity:user.name}' --output table
```

**PowerShell 7:**

```powershell
az login --service-principal --username $env:ARM_CLIENT_ID --password $env:ARM_CLIENT_SECRET --tenant $env:ARM_TENANT_ID --output none
az account set --subscription $env:ARM_SUBSCRIPTION_ID
az account show --query '{subscription:id,tenant:tenantId,identity:user.name}' --output table
```

### Initialize State Storage

After signing in, run this once per checkout before the setup script or manual OpenTofu commands:

```powershell
pwsh -NoProfile -File ./.github/scripts/Initialize-PrerequisiteState.ps1
```

If Actions uses a custom `deployment_name`, pass the identical value with `-DeploymentName`. The initializer prints the state resource group, account, container and blob key. Later `tofu init` calls reuse the cached backend configuration. Do not use a different backend for local Phase2 or destroy.



---


## Phase 1: Deploy the Core Infrastructure used by the Labs

Edit [infra/terraform.tfvars](infra/terraform.tfvars) for your tenant, subscription, region and resource names. For a new lab, start with:

```hcl
num_of_labusers             = 0
avd_session_host_count      = 0
avd_image_version           = null
avd_admin_password          = null
avd_registration_expiration = null
```

**Both shells:**

```text
tofu -chdir=infra init
tofu -chdir=infra validate
tofu -chdir=infra plan -out=foundation.tfplan
```

Review the plan, then apply:

```text
tofu -chdir=infra apply foundation.tfplan
tofu -chdir=infra output packer_configuration
```

This creates the shared infrastructure, including the gallery and AVD control plane, without lab users or session-host VMs. Do not reset user/host counts to zero on a populated lab.


---



## Phase 2: Build the Lab Image with Packer

Edit [packer/build.pkrvars.json](packer/build.pkrvars.json): match the subscription, tenant, location, gallery resource group, gallery name and image definition to the Phase 1 `packer_configuration` output. Choose a new numeric `image_version`, such as `1.0.0`; existing versions cannot be overwritten.

For this direct local build, leave `virtual_network_name`, `virtual_network_resource_group_name` and `virtual_network_subnet_name` as empty strings. Packer creates a temporary public-IP VM and restricts inbound access using `PKR_VAR_allowed_inbound_ip_addresses` from the `MYIP` step. Do not leave that environment variable unset: the template defaults to unrestricted access. The container needs outbound WinRM TCP 5985 connectivity; this path uses HTTP, so use only an approved lab environment. Setting the VNet fields instead selects a private build and requires private network connectivity from the container.

**Both shells:**

```text
packer init packer/windows11
packer validate -var-file=packer/build.pkrvars.json packer/windows11
packer build -var-file=packer/build.pkrvars.json packer/windows11
```

Wait for successful build and gallery publication before Phase 3. Packer uses your Azure CLI SPN session. No workflow dispatch or runner registration is needed for these commands.


---


## Phase 3: Deploy Lab Workstations (via AVD)

Update [infra/terraform.tfvars](infra/terraform.tfvars) with the desired user/host counts and the exact image version published in Phase 2:

```hcl
num_of_labusers        = 5
avd_session_host_count = 2
avd_image_version      = "1.0.4"
```

Remove `avd_admin_password = null` from that file so the password environment variable below takes effect. Enter a 12-123 character Windows-compliant password when prompted. These commands generate a fresh registration expiry and override the tfvars timestamp. Run Phase 3 shortly before onboarding: lab-user TAPs expire after eight hours.

**Bash: plan with the password held in the process environment:**

```bash
read -r -s -p 'Session-host administrator password: ' TF_VAR_avd_admin_password
printf '\n'
export TF_VAR_avd_admin_password
registration_expiry=$(date -u -d '+7 days' '+%Y-%m-%dT%H:%M:%SZ')
tofu -chdir=infra plan \
  -var="avd_registration_expiration=$registration_expiry" \
  -out=avd.tfplan
unset TF_VAR_avd_admin_password
```

**PowerShell 7: plan with the password held in the process environment:**

```powershell
$password = Read-Host 'Session-host administrator password' -AsSecureString
try {
    $env:TF_VAR_avd_admin_password = [System.Net.NetworkCredential]::new('', $password).Password
    $registrationExpiry = [DateTimeOffset]::UtcNow.AddDays(7).ToString('yyyy-MM-ddTHH:mm:ssZ')
    tofu -chdir=infra plan -var="avd_registration_expiration=$registrationExpiry" -out=avd.tfplan
} finally {
    Remove-Item Env:TF_VAR_avd_admin_password -ErrorAction SilentlyContinue
    $password.Dispose()
}
```

Only after a successful plan, review it and apply. A saved plan contains the password and does not prompt again.

**Both shells:**

```text
tofu -chdir=infra apply avd.tfplan
tofu -chdir=infra output avd_configuration
tofu -chdir=infra output -raw lab_users_csv_path
```

Allow registration to finish and confirm the hosts are `Available` in the AVD host pool before distributing credentials. Keep the staff CSV private: it contains plaintext passwords and TAPs. Delete saved plans after use, retain state securely, and supply the same administrator password and a fresh expiry for later plans.
