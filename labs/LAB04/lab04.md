# LAB04 - Web tier: load balancer and two Ubuntu VMs

[Lab guides](../LabGuides.md) | [Previous: LAB03 - SQL Server on a Windows VM](../LAB03/lab03.md) | [Next: LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts](../LAB05/lab05.md)

You deploy a public Standard load balancer in front of two Ubuntu VMs in different availability zones. Each VM builds the eShopOnWeb store from GitHub when it first boots and serves it from the LAB03 database. Later labs build on this tier.

A browser reaches the load balancer's public IP address on port 80. The load balancer sends each new connection to a VM that is passing its health check, and nginx on that VM hands the request to the store, which listens on port 5000 of the same VM. The store reads its two SQL connection strings from your key vault, then connects to `sql${NNN}${suffix}` in the `database` subnet on port 1433. The VM reads the vault with its managed identity, an identity Azure creates for the VM, so no password is stored on it. The VMs have no public IP address. You sign in to them through Bastion over SSH with a private key you keep in Key Vault, and their outbound internet traffic leaves through the load balancer.

## Before you start

- [ ] Signed in to `https://portal.azure.com` as your lab user, `${LabUserXXX}@msftlabs.org`.
- [ ] LAB01, LAB02 and LAB03 are complete. You need `labuser${NNN}-vnet` with the `frontend` subnet and `frontend-nsg` (rules `Allow-Bastion-SSH`, `Allow-LB-Probe` and `Allow-Web`), Bastion, the storage account `stlabuser${NNN}${suffix}` with the `scripts` container, the key vault `kv-labuser${NNN}-${suffix}` with `sqladmin-password`, `law-labuser${NNN}-${suffix}`, and the running SQL VM `sql${NNN}${suffix}` with the eShopOnWeb databases loaded.
- [ ] You know your lab user name, your lab user number and your suffix from LAB02.
- [ ] You have the two files in `C:\labs\LAB04\assets` on your lab desktop: [web-init.sh](assets/web-init.sh) and [cloud-init.yaml](assets/cloud-init.yaml).
- [ ] You know the `sqlAdmin` password from LAB03.
- [ ] PowerShell 7, the Azure CLI and `ssh-keygen` are available on your lab desktop.

Replace these placeholders with your own values wherever they appear in steps, commands and files:

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`     |

Lower-case names use the literal prefix and your number, for example `lb-labuser${NNN}`. Your resource group is `LAB-${LabUserXXX}`.

---

## 4a. Prepare the SSH key, the secrets and the script

- [ ] 1. Generate an SSH key pair

  1. Open **PowerShell 7** on your lab desktop.
  2. Create the `.ssh` folder if it doesn't exist and generate the key. Replace `001` in the `$NNN` line with your lab user number. `ssh-keygen` writes the private key to `web${NNN}_rsa.pem` and the public key to `web${NNN}_rsa.pem.pub`:

  ```powershell
  # replace with your values
  $NNN = '001'
  New-Item -ItemType Directory $HOME\.ssh -Force | Out-Null
  ssh-keygen -m PEM -t rsa -b 4096 -f "$HOME\.ssh\web${NNN}_rsa.pem" -N ""
  ```

  3. Print the first line of the private key and the whole public key:

  ```powershell
  # replace with your values
  $NNN = '001'
  Get-Content "$HOME\.ssh\web${NNN}_rsa.pem" -TotalCount 1
  Get-Content "$HOME\.ssh\web${NNN}_rsa.pem.pub"
  ```

  Verify that the first command prints `-----BEGIN RSA PRIVATE KEY-----` and the second prints one line that starts with `ssh-rsa`. You paste that one line into the VM wizard in step 13.

  An SSH key pair is two linked files. The public key goes onto the VM when you create it, and anyone who holds the matching private key can sign in. The private key stays with you. Azure also switches off SSH password sign-in on a VM that uses SSH keys ([Detailed steps: Create and manage SSH keys for authentication to a Linux VM in Azure](https://learn.microsoft.com/en-us/azure/virtual-machines/linux/create-ssh-keys-detailed)), so the private key is the only way in as `labAdmin`, the account you create in step 13.

  `-t rsa -b 4096` makes a 4096-bit RSA key, and `-f` sets the file name. `-m PEM` writes the private key in PEM format. That matters because Azure Bastion accepts a private key from Key Vault only if it begins with `-----BEGIN RSA PRIVATE KEY-----` and ends with `-----END RSA PRIVATE KEY-----` ([Create an SSH connection to a Linux VM using Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-connect-vm-ssh-linux)).

  `-N ""` leaves the key without a passphrase. Microsoft recommends a passphrase, because without one anyone who gets the file can sign in to any server that has the public key. Here the file stays on your lab desktop and in your key vault, and an empty passphrase means there's nothing to type when Bastion connects.

---

- [ ] 2. Store the private key in Key Vault

  Store the private key in your key vault so that Bastion can read it in step 17. Run the commands in PowerShell 7 with the Azure CLI signed in as your lab user.

  1. Sign in with the Azure CLI. A sign-in prompt opens: sign in as `${LabUserXXX}@msftlabs.org`.

  ```powershell
  az login
  ```

  2. Store the key file as a secret:

  ```powershell
  # replace with your values
  $NNN    = '001'
  $suffix = 'bmm1979'
  az keyvault secret set --vault-name "kv-labuser${NNN}-${suffix}" --name web-ssh-private-key --file "$HOME\.ssh\web${NNN}_rsa.pem"
  ```

  Verify that the command returns the secret with `"enabled": true` in its attributes. You see the secret in the portal list in step 3.

  You store the key with the CLI because saving a private key through the Key Vault portal blade interferes with its formatting, and the Bastion sign-in then fails ([Create an SSH connection to a Linux VM using Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-connect-vm-ssh-linux)). A multi-line secret can't be passed on the command line, so you give `az keyvault secret set` the key file with `--file` ([Store a multi-line secret in Azure Key Vault](https://learn.microsoft.com/en-us/azure/key-vault/secrets/multiline-secrets)).

  The Basic SKU Bastion from LAB01 can read the private key from the vault when you connect, so you never paste it into a session. That needs List and Get access to the secrets in the vault ([Create an SSH connection to a Linux VM using Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-connect-vm-ssh-linux)). Your **Key Vault Secrets Officer** role from LAB02 covers it, because that role can perform any action on a vault's secrets except manage permissions ([Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)).

---

- [ ] 3. Create the two connection-string secrets

  ![The Create a secret page for key vault kv-labuser001-bmm1979 with Upload options Manual, Name eshop-catalog-connection (A), a masked Secret value (B) and the Create button (C)](images/01-kv-create-secret.png)

  1. In the search box at the top of the portal, type `Key vaults`, then select **Key vaults** under **Services**.
  2. Select `kv-labuser${NNN}-${suffix}`.
  3. In the left menu, under **Objects**, select **Secrets**, then select **Generate/Import** on the toolbar. The **Create a secret** page opens.
  4. Type the first secret's name in **Name** (A) and its value in **Secret value** (B), leave the other fields on their defaults, then select **Create** (C). Repeat actions 3 and 4 for the second secret.

  Secret 1, name and value:

  ```text
  eshop-catalog-connection
  ```

  ```text
  Server=sql${NNN}${suffix};Database=Microsoft.eShopOnWeb.CatalogDb;User Id=sqlAdmin;Password=<sqlAdmin-password>;Encrypt=True;TrustServerCertificate=True;
  ```

  Secret 2, name and value:

  ```text
  eshop-identity-connection
  ```

  ```text
  Server=sql${NNN}${suffix};Database=Microsoft.eShopOnWeb.Identity;User Id=sqlAdmin;Password=<sqlAdmin-password>;Encrypt=True;TrustServerCertificate=True;
  ```

  Replace `${NNN}` and `${suffix}` in these strings with your values. In each string, replace `<sqlAdmin-password>` with your `sqlAdmin` password from LAB03, without the angle brackets.

  ![The Secrets list of the key vault showing five enabled secrets, with eshop-catalog-connection, eshop-identity-connection and web-ssh-private-key marked (A)](images/02-kv-secrets-list.png)

  Verify that the **Secrets** list shows `eshop-catalog-connection`, `eshop-identity-connection` and `web-ssh-private-key` (A), all `Enabled`, next to the secrets from LAB02 and LAB03.

  In each string, `Server` is the SQL VM's name, `Database` is one of the two databases LAB03 loaded, and `User Id` and `Password` are the `sqlAdmin` login from LAB03. The string has no port, so the .NET SQL client connects to the default, 1433 ([Connection strings for Microsoft.Data.SqlClient](https://learn.microsoft.com/en-us/sql/connect/ado-net/connection-strings)). That's the port `Allow-Frontend-to-SQL` from LAB01 opens from `frontend` to `database`.

  The VM's name is enough as the server name, because in a Resource Manager virtual network all VMs share the same DNS suffix and the full domain name isn't needed ([Configure DNS name resolution for Azure virtual networks](https://learn.microsoft.com/en-us/azure/virtual-network/virtual-networks-name-resolution-for-vms-and-role-instances)). `TrustServerCertificate=True` is the connection-string form of the `-C` switch you used with `sqlcmd` in LAB03: the instance's certificate isn't issued by a trusted authority.

  The strings sit in the vault so the password never goes into the cloud-init file you paste in step 13f. When the store starts in a non-development environment, it reads the Key Vault named in `AZURE_KEY_VAULT_ENDPOINT` with `DefaultAzureCredential`, which on an Azure VM uses the VM's managed identity. It then fetches the secrets named in `AZURE_SQL_CATALOG_CONNECTION_STRING_KEY` and `AZURE_SQL_IDENTITY_CONNECTION_STRING_KEY`. `web-init.sh` sets those three variables. This behaviour comes from the eShopOnWeb source at the commit the lab pins, not from Azure documentation.

---

- [ ] 4. Upload the web script

  ![The scripts container listing Load-eShopData.ps1 and eshop-init.sql, with the Upload blob pane showing 1 file selected, web-init.sh (A), and the Upload button (B)](images/03-upload-web-init.png)

  1. In the search box at the top of the portal, type `Storage accounts`, then select **Storage accounts** under **Services**.
  2. Select `stlabuser${NNN}${suffix}`.
  3. In the left menu, under **Data storage**, select **Containers**, then select `scripts`. The container lists `Load-eShopData.ps1` and `eshop-init.sql` from LAB03.
  4. Select **Upload** on the toolbar. The **Upload blob** pane opens on the right.
  5. In the pane, select **Browse for files**. In the file chooser, type the path below in the address bar, press **Enter**, and choose `web-init.sh` (A).

     ```text
     C:\labs\LAB04\assets
     ```

  6. Select **Upload** (B). `web-init.sh` needs no edits: it reads your key vault name from the `lab.env` file that cloud-init writes on each VM (step 13f).

  ![The scripts container listing web-init.sh (A) together with the files from LAB03](images/04-scripts-container.png)

  Verify that the container lists `web-init.sh` (A) next to `Load-eShopData.ps1` and `eshop-init.sql`.

  cloud-init is the first-boot configuration tool in Ubuntu's Azure images. It installs packages and writes files while the VM boots for the first time ([cloud-init support for virtual machines in Azure](https://learn.microsoft.com/en-us/azure/virtual-machines/linux/using-cloud-init)). In step 13f you paste a small cloud-init file into each VM. It holds only your two resource names and a bootstrap script that downloads `web-init.sh` from the `scripts` container and runs it as root.

  `web-init.sh` installs nginx, git and the .NET 8 SDK, clones eShopOnWeb from GitHub at a pinned commit so every VM builds the same code, publishes the web project to `/opt/eshop`, and creates a `systemd` service that runs it on `127.0.0.1:5000`. nginx listens on port 80 and forwards requests to that service ([Host ASP.NET Core on Linux with Nginx](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/linux-nginx)). .NET is available in the Ubuntu package feeds ([Install .NET SDK or .NET Runtime on Ubuntu](https://learn.microsoft.com/en-us/dotnet/core/install/linux-ubuntu-install)).

  The store answers on port 80 over HTTP only. The app calls `UseHttpsRedirection`, but the middleware redirects only when it can find an HTTPS port, and here there is none ([Enforce HTTPS in ASP.NET Core](https://learn.microsoft.com/en-us/aspnet/core/security/enforcing-ssl)). The app marks its sign-in cookie secure, so sign-in and checkout need HTTPS and you can only browse the catalog.

---

## 4b. Create the public load balancer

- [ ] 5. Basics

  ![The Create load balancer Basics tab with Resource group LAB-LabUser001 (A), Name lb-labuser001 (B), Type Public (C) and the Next: Frontend IP configuration button (D)](images/05-lb-basics.png)

  1. In the search box at the top of the portal, type `Load balancers`, then select **Load balancers** under **Services**.
  2. Select **Create**. The **Create load balancer** wizard opens.
  3. On **Basics**, select the existing resource group `LAB-${LabUserXXX}` (A) and type the load balancer name in **Name** (B):

  ```text
  lb-labuser${NNN}
  ```

  4. Set **Type** (C) to `Public`. The default is `Internal`. Browsers on the internet have to reach the store, so the load balancer needs a public address.
  5. Select **Next : Frontend IP configuration** (D).

  Verify that **Type** shows `Public` and **SKU** shows `Standard`. The **Gateway** option under **SKU** is greyed out.

  Azure Load Balancer works at layer 4, the transport layer: it spreads inbound TCP and UDP flows across the VMs in a backend pool ([What is Azure Load Balancer?](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-overview)). A public load balancer takes traffic on a public IP address. An internal one is reachable only from inside your virtual network ([Reliability in Azure Load Balancer](https://learn.microsoft.com/en-us/azure/reliability/reliability-load-balancer)).

  A load balancer has four parts. A frontend IP configuration receives the traffic, a backend pool holds the VMs, load-balancing rules map a frontend port to a backend port, and health probes check each VM. Steps 6 to 8 build them in that order, and step 9 adds an outbound rule.

  Azure Load Balancer has two current SKUs, Standard and Gateway, and Basic was retired on September 30, 2025 ([What is Azure Load Balancer?](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-overview)). Gateway directs traffic to network virtual appliances, so the portal doesn't let you pick it here, and it greys out the **Global** tier as well. **Global** is the cross-region tier. **Regional** load-balances within one region ([Azure Load Balancer portal settings](https://learn.microsoft.com/en-us/azure/load-balancer/manage)).

---

- [ ] 6. Frontend IP configuration and public IP

  ![The Add frontend IP configuration pane with an empty Name (A), IP version IPv4 (B), IP type IP address (C) and the Public IP address drop-down with its Create new link (D)](images/06-lb-frontend-pane.png)

  1. On **Frontend IP configuration**, select **Add a frontend IP configuration**. The **Add frontend IP configuration** pane opens on the right.
  2. In **Name** (A), type the frontend name:

  ```text
  fe-web
  ```

  3. Next to **Public IP address**, select **Create new** (D). The **Add a public IP address** pane opens on top of the frontend pane.

  ![The Add a public IP address pane with Name pip-lb-labuser001 (A), SKU Standard, Tier Regional, Assignment Static, Availability zone Zone-redundant (B), Routing preference Microsoft network (C) and Save (D)](images/08-lb-pip-pane.png)

  4. In **Name** (A), type the public IP name:

  ```text
  pip-lb-labuser${NNN}
  ```

  ![The availability zone list open with No Zone, Zone-redundant (A), 3, 2 and 1](images/07-lb-pip-zones.png)

  5. Leave **Availability zone** (B) on `Zone-redundant` (A). Press **Tab** so the portal registers the name, and select the **Save** that belongs to the **Add a public IP address** pane (D in the public IP image), not the one at the bottom of the frontend pane.

  ![The Add frontend IP configuration pane with Name fe-web (A), Public IP address (new) pip-lb-labuser001 (B) and Save (C)](images/09-lb-frontend-pane-saved.png)

  6. Back in the frontend pane, check that **Public IP address** shows `(new) pip-lb-labuser${NNN}` (B), then select **Save** (C) at the bottom of the frontend pane.

  ![The Frontend IP configuration tab listing fe-web with the address (new) pip-lb-labuser001 (A) and the Next: Backend pools button (B)](images/10-lb-frontend-tab.png)

  7. Select **Next : Backend pools** (B).

  Verify that the grid lists `fe-web` (A) with the address `(new) pip-lb-labuser${NNN}`.

  The frontend IP configuration is the address clients connect to. A public load balancer uses a public IP address resource for it, which is why this step creates `pip-lb-labuser${NNN}` ([Reliability in Azure Load Balancer](https://learn.microsoft.com/en-us/azure/reliability/reliability-load-balancer)).

  A zone-redundant public IP is created in multiple zones of the region and survives the loss of any single zone ([Public IP addresses](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/public-ip-addresses)). With zone redundancy on the load balancer, one or more availability zones can fail and the data path survives as long as one zone in the region stays healthy ([Quickstart: Create a public load balancer to load balance VMs by using the Azure portal](https://learn.microsoft.com/en-us/azure/load-balancer/quickstart-load-balancer-standard-public-portal)). The two VMs in steps 13 and 14 sit in zone 1 and zone 2, so a zone outage leaves one of them serving.

  Standard public IP addresses use static assignment, so the address stays with the resource until you delete it ([Azure Load Balancer portal settings](https://learn.microsoft.com/en-us/azure/load-balancer/manage)). A Standard public IP is also closed to inbound traffic when it's a frontend, until a network security group allows the traffic ([Public IP addresses](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/public-ip-addresses)). That's why LAB01 gave `frontend-nsg` the `Allow-Web` rule for port 80.

---

- [ ] 7. Backend pool

  ![The Add backend pool page with Name be-web (A), Virtual network labuser001-vnet (B), Backend Pool Configuration NIC (C) and Save (D)](images/11-lb-backend-pane.png)

  1. On **Backend pools**, select **Add a backend pool**. The **Add backend pool** page opens.
  2. In **Name** (A), type the pool name:

  ```text
  be-web
  ```

  3. Open **Virtual network** (B) and select `labuser${NNN}-vnet`.
  4. Leave **Backend Pool Configuration** (C) on `NIC`. The other option is `IP address`.
  5. Select **Save** (D). The page closes.
  6. Select **Next : Inbound rules**.

  Verify that the **Backend pools** tab shows `be-web`.

  The backend pool is the group of VMs that receive the traffic. It's empty now. Each VM joins it on its **Networking** tab when you create the VM in steps 13 and 14. `NIC` means the pool holds the VMs' network interfaces. A pool configured by IP address behaves as a Basic load balancer with default outbound enabled, and Microsoft recommends configuring the pool by NIC for a secure-by-default setup ([Outbound rules for Azure Load Balancer](https://learn.microsoft.com/en-us/azure/load-balancer/outbound-rules)).

---

- [ ] 8. Inbound rule and health probe

  On **Inbound rules**, select **Add a load balancing rule**. The **Add load balancing rule** pane opens on the right.

  - [ ] 8a. Name the rule and pick the frontend and pool

    ![The Add load balancing rule pane with defaults: an empty Name (A), Frontend IP address (B), Backend pool (C), Protocol TCP with Port and Backend port (D), Health probe with its Create new link (E) and Save (F)](images/12-lb-rule-pane-default.png)

    1. In **Name** (A), type the rule name:

    ```text
    rule-http-80
    ```

    2. Open **Frontend IP address** (B) and select `fe-web (To be created)`.
    3. Open **Backend pool** (C) and select `be-web`.
    4. Type `80` in **Port** and `80` in **Backend port** (D).

    Verify that **Frontend IP address** shows `fe-web (To be created)` and **Backend pool** shows `be-web`.

  - [ ] 8b. Create the health probe

    1. Next to **Health probe**, select **Create new** (E). The health probe pane opens on top of the rule pane.

    ![The health probe pane with Name probe-health (A), Protocol HTTP (B), Port 80 (C), Path /health (D) and Interval 5 (E)](images/13-lb-probe-pane.png)

    2. In **Name** (A), type the probe name:

    ```text
    probe-health
    ```

    ![The probe Protocol list open with TCP, HTTP (A) and HTTPS](images/14-lb-probe-protocol.png)

    3. Open **Protocol** and choose `HTTP` (A). The default is `TCP`. The **Path** box appears only for HTTP and HTTPS.
    4. In **Path** (D), replace the default `/` with:

    ```text
    /health
    ```

    5. **Port** (C) already reads `80`, filled in from the rule.
    6. Scroll to the bottom of the probe pane and select its own **Save**, not the rule pane's.

    Verify that **Health probe** now shows `(new) probe-health (HTTP:80/health)`.

  - [ ] 8c. Finish the rule

    ![The Session persistence list open with None (A), Source IP and Source IP and protocol](images/15-lb-rule-session-persistence.png)

    1. Leave **Session persistence** on `None` (A).

    ![The completed Add load balancing rule pane: Name rule-http-80 (A), fe-web (B), be-web (C), TCP 80 80 (D), probe-health (E), Session persistence None (F), Idle timeout 4 (G)](images/16-lb-rule-filled.png)

    2. Compare the pane with the screenshot before you go on.

    ![The lower half of the rule pane with Enable TCP Reset (A) and Enable Floating IP (B) unchecked and the SNAT option Use outbound rules selected (C) above Save (D)](images/17-lb-rule-snat.png)

    3. Scroll down. Under **Outbound source network address translation (SNAT)** keep `(Recommended) Use outbound rules to provide backend pool members access to the internet` (C). Step 9 adds that outbound rule.
    4. Select **Save** (D).

    ![The Inbound rules tab listing rule-http-80 with fe-web, be-web, probe-health, 80 and 80 (A) and the Next: Outbound rule button (B)](images/18-lb-inbound-saved.png)

    5. Select **Next : Outbound rule** (B).

    Verify that the grid lists `rule-http-80` (A) with `fe-web`, `be-web`, `probe-health`, `80` and `80`.

  A load-balancing rule maps a frontend IP address and port to a port on the backend instances ([Azure Load Balancer components](https://learn.microsoft.com/en-us/azure/load-balancer/components)). `rule-http-80` takes connections that arrive at `fe-web` on port 80 and sends them to port 80 on a VM in `be-web`. Both ports are 80 because nginx on the VMs listens on 80.

  The health probe is how the load balancer decides which VMs may receive new connections. `probe-health` sends an HTTP GET for `/health` to port 80 on each VM every 5 seconds, and a VM that answers with anything other than 200 gets no new connections. Outbound connectivity isn't affected. The probe is HTTP and not TCP because a TCP probe only completes a TCP handshake with the port, so it would pass whenever nginx accepted connections, even with the app behind it broken ([Azure Load Balancer health probes](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-custom-probe-overview)). Probes come from `168.63.129.16`, and the `AzureLoadBalancer` service tag in your network security groups identifies that address. That's the `Allow-LB-Probe` rule LAB01 put on `frontend-nsg`.

  The app has its own `/health` page, but it can't be the probe path here. It runs two checks, and one of them calls a separate `PublicApi` service that this lab doesn't deploy. If any check is unhealthy, the overall status is unhealthy, and an unhealthy status returns HTTP 503 ([Health checks in ASP.NET Core](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/health-checks)), so the probe would fail on every VM. Instead, `web-init.sh` makes nginx answer `/health` with the app's `home_page_health_check` page. That check requests the home page and looks for a product name, so it also fails when the VM can't read Key Vault or reach the database. It requests whatever Host header it receives, so nginx sets the Host to `127.0.0.1` for this path and the check never leaves the VM. The two checks and the home-page check come from the eShopOnWeb source, not from Azure documentation.

  With **Session persistence** `None`, the load balancer hashes each connection and routes it to a healthy instance, and any stickiness that gives lasts only within a transport session ([Azure Load Balancer distribution modes](https://learn.microsoft.com/en-us/azure/load-balancer/distribution-mode-concepts)). A browser opens new connections, so one client reaches both VMs. The store keeps baskets in the database, so that works.

---

- [ ] 9. Outbound rule

  ![The Add outbound rule pane with Name out-web (A), Frontend IP address fe-web (B), Protocol All (C), Backend pool be-web (D), Choose by and Allocated outbound ports (E) and Save (F)](images/19-lb-outbound-pane.png)

  1. On **Outbound rules**, select **Add an outbound rule**. The **Add outbound rule** pane opens on the right.
  2. In **Name** (A), type the rule name:

  ```text
  out-web
  ```

  3. The **Frontend IP address** box (B) is a multi-select: tick `fe-web (To be created)` and close the list.
  4. Open **Backend pool** (D) and select `be-web (0 instances)`.

  ![The Choose by list open with Allocated outbound ports (per instance) (A) and Maximum number of backend instances](images/20-lb-outbound-choose-by.png)

  5. Leave **Choose by** (E) on `Allocated outbound ports (per instance)` (A).
  6. Select **Save** (F).

  ![The Outbound rules tab listing out-web with fe-web, be-web, All and 0 (A) and the Next: Tags button (B)](images/21-lb-outbound-saved.png)

  7. Select **Next : Tags** (B).

  Verify that the grid lists `out-web` (A) with `fe-web`, `be-web`, `All` and `0`.

  The VMs need the internet on first boot for the Ubuntu package feeds, GitHub and NuGet. `frontend` is a private subnet (LAB01), so its VMs have no default outbound access and need an explicit method ([Use Source Network Address Translation (SNAT) for outbound connections](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-outbound-connections)). A VM placed in the backend pool of a Standard load balancer loses default outbound access in any case ([Quickstart: Create a public load balancer to load balance VMs by using the Azure portal](https://learn.microsoft.com/en-us/azure/load-balancer/quickstart-load-balancer-standard-public-portal)). An outbound rule lets the backend instances use the load balancer's frontend IP for outbound connections. The load balancer does this with source network address translation (SNAT): it replaces each VM's private address with the public IP of `fe-web`. Azure rates NAT Gateway as the best outbound method, but this lab uses the outbound rule so it adds no extra resource. Step 17 shows it works: the build can't finish without outbound access.

  Each public IP address gives the load balancer up to 64,000 ephemeral ports for SNAT, shared among the VMs in the backend pool. For two VMs, an outbound rule can give each a maximum of 32,000 ([Outbound rules for Azure Load Balancer](https://learn.microsoft.com/en-us/azure/load-balancer/outbound-rules)). `Allocated outbound ports (per instance)` left at `0` makes Azure assign the number automatically from the number of frontend IP addresses and backend instances.

---

- [ ] 10. Tags, review and create

  ![The Tags tab with Name LabUser (A), Value LabUser001 (B), Resource 2 selected (C) and the Next: Review + create button (D)](images/22-lb-tags.png)

  1. On **Tags**, click in **Name** (A) and pick the `LabUser` suggestion, then type your lab user name in **Value** (B):

  ```text
  ${LabUserXXX}
  ```

  2. Leave **Resource** (C) on `2 selected`. Leave the second, empty row alone.
  3. Select **Next : Review + create** (D).

  ![The Review + create tab with the Validation passed banner (A) and the Create button (B)](images/23-lb-review.png)

  4. On **Review + create**, wait for the **Validation passed** banner (A), then select **Create** (B).

  ![The deployment page with Your deployment is complete (A) and the Go to resource button (B)](images/24-lb-deployment-complete.png)

  5. Wait for the deployment page. Verify that it reads **Your deployment is complete** (A), then select **Go to resource** (B).

  Tags are name and value pairs that help you identify resources. Resources don't inherit the tags you apply to a resource group or a subscription ([Use tags to organize your Azure resources and management hierarchy](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/tag-resources)), so each resource needs its own `LabUser` tag. **Resource** `2 selected` puts the tag on the load balancer and the public IP, the two resources this wizard creates.

---

- [ ] 11. Check the load balancer

  ![The load balancer Overview with SKU Standard and Tier Regional (A), the frontend IP address with the public IP blurred (B), the backend pool, rule, probe and outbound rule (C) and the tag (D)](images/25-lb-overview.png)

  After **Go to resource** you're on the **Overview** of `lb-labuser${NNN}`. If you left the page, search for `Load balancers` and select `lb-labuser${NNN}`.

  1. Copy the frontend IP address (B). The rest of this lab calls it `<load-balancer-IP>`.

  Verify that **Overview** shows `Standard` and `Regional` (A), the pool `be-web`, the rule `rule-http-80 (Tcp/80)`, the probe `probe-health (Http:80/health)` and the outbound rule `out-web` (C), and the tag `LabUser : ${LabUserXXX}` (D).

---

- [ ] 12. Send the logs and metrics to the workspace

  Add one diagnostic setting to the load balancer and one to its public IP. Both send to the workspace from LAB02.

  - [ ] 12a. The load balancer

    ![The Diagnostic setting page for lb-labuser001 with name send-to-law (A), allLogs (B), AllMetrics (C), Send to Log Analytics workspace with law-labuser001-bmm1979 (D) and Save (E)](images/26-lb-diag-setting.png)

    1. Open `lb-labuser${NNN}`. In the left menu, under **Monitoring**, select **Diagnostic settings**, then select **Add diagnostic setting**. The **Diagnostic setting** page opens.
    2. In **Diagnostic setting name** (A), type:

    ```text
    send-to-law
    ```

    3. Under **Logs**, tick `allLogs` (B). That ticks and greys out its one category, `Load Balancer Health Event`.
    4. Under **Metrics**, tick `AllMetrics` (C).
    5. Tick **Send to Log Analytics workspace** (D), then select your subscription and `law-labuser${NNN}-${suffix}`.
    6. Select **Save** (E).

    ![The lb-labuser001 Diagnostic settings list with the send-to-law row (A)](images/27-lb-diag-saved.png)

    Verify that the list shows `send-to-law` (A) with `law-labuser${NNN}-${suffix}` as its workspace.

  - [ ] 12b. The public IP

    ![The Diagnostic setting page for pip-lb-labuser001 with name send-to-law (A), allLogs (B), AllMetrics (C), the workspace destination (D) and Save (E)](images/28-pip-diag-setting.png)

    1. Open `pip-lb-labuser${NNN}` from your resource group `LAB-${LabUserXXX}`. In the left menu, under **Monitoring**, select **Diagnostic settings**, then select **Add diagnostic setting**.
    2. In **Diagnostic setting name** (A), type:

    ```text
    send-to-law
    ```

    3. Tick `allLogs` (B) and `AllMetrics` (C), and leave `audit` unticked. `allLogs` ticks and greys out its three categories: `DDoS protection notifications`, `Flow logs of DDoS mitigation decisions` and `Reports of DDoS mitigations`.
    4. Tick **Send to Log Analytics workspace** (D), then select your subscription and `law-labuser${NNN}-${suffix}`.
    5. Select **Save** (E).

    ![The pip-lb-labuser001 Diagnostic settings list with the send-to-law row (A)](images/29-pip-diag-saved.png)

    Verify that the list shows `send-to-law` (A).

  A diagnostic setting collects resource logs and platform metrics from one resource and sends them to a destination, here your Log Analytics workspace ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings)). Standard load balancers expose multi-dimensional metrics, among them **Data Path Availability** and **Health Probe Status**, and you write them out with the **AllMetrics** category. With an empty backend pool the load balancer has no valid data paths to test, so Data Path Availability has no data until the VMs join the pool ([Standard load balancer diagnostics with metrics, alerts, and resource health](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-standard-diagnostics)). You read Health Probe Status in step 19.

---

## 4c. Create the two web VMs

- [ ] 13. Create `web${NNN}${suffix}z1` in zone 1

  Create the first VM with the **Create a virtual machine** wizard. Work through the tabs in order and don't select **Review + create** until 13g.

  1. In the search box at the top of the portal, type `Virtual machines`, then select **Virtual machines** under **Services**.
  2. Select **Create**, then **Azure virtual machine**.

  - [ ] 13a. Basics

    ![The Create a virtual machine Basics tab with the VM name web001bmm1979z1 (A), Availability zone Zone 1 (B) and Security type Trusted launch virtual machines (C)](images/30-vm-basics.png)

    1. On **Basics**, under **Project details**, select the existing resource group `LAB-${LabUserXXX}`. Don't create a new one.
    2. Under **Instance details**, type the VM name in **Virtual machine name** (A). Replace `${NNN}` and `${suffix}` with your values:

    ```text
    web${NNN}${suffix}z1
    ```

    If you see the red message `This resource name is not available in the current scope. Please choose a different name.` under the name, a VM with that name already exists.

    3. Open **Availability options** and choose `Availability zone`.
    4. Open **Availability zone** (B) and choose `Zone 1`.

    ![The open Image list with the Ubuntu Server 24.04 LTS - x64 Gen2 entry marked (A) below a recent SQL Server image](images/31-vm-image-list.png)

    5. Open the **Image** list and choose `Ubuntu Server 24.04 LTS - x64 Gen2` (A). **VM architecture** stays `x64`.

    ![The Select a VM size page with D2s_v5 typed in the search box (A), the D2s_v5 row (B) and the Select button (C)](images/34-vm-size-picker.png)

    6. For **Size**, select **See all sizes**. The **Select a VM size** page opens. Type `D2s_v5` in the search box (A), select the `D2s_v5` row (B) and select **Select** (C). Back on **Basics**, **Size** shows `Standard_D2s_v5 - 2 vcpus, 8 GiB memory` with its monthly estimate.

    ![The Basics tab scrolled to Size (A), Authentication type SSH public key (B), Username labAdmin (C), SSH public key source Use existing public key (D), the pasted public key (E) and Public inbound ports (F)](images/32-vm-basics-admin.png)

    7. Scroll down to **Administrator account** and keep **Authentication type** (B) on `SSH public key`.
    8. In **Username** (C), replace `azureuser` with:

    ```text
    labAdmin
    ```

    ![The SSH public key source list open with Use existing public key (A) and the Username field (B)](images/33-vm-ssh-key-source.png)

    9. Open **SSH public key source** (D) and choose `Use existing public key` (A). The default, `Generate new key pair`, shows **SSH Key Type** and **Key pair name** fields instead of a key box.
    10. Paste the single line you printed from `web${NNN}_rsa.pem.pub` in step 1 into the public key box that appears (E). To print the line again, run `Get-Content "$HOME\.ssh\web${NNN}_rsa.pem.pub"` in PowerShell 7. The line starts with `ssh-rsa`.

    ![The bottom of the Basics tab with Public inbound ports None (A) and the Next button (B)](images/35-vm-basics-ports.png)

    11. Scroll to **Inbound port rules**. Set **Public inbound ports** to `None` (A). The default is `Allow selected ports`.
    12. Select **Next** (B) to go to **Disks**.

    Verify that **Size** is `Standard_D2s_v5`, **Username** is `labAdmin`, **SSH public key source** is `Use existing public key`, **Authentication type** is `SSH public key` and **Public inbound ports** is `None`.

    A Linux VM name is 1 to 64 characters and can't end with a period or a hyphen ([Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)). The `z1` at the end says which zone the VM is in. `D2s_v5` reads as family D, 2 vCPUs, `s` for Premium Storage capable, and version 5 ([Azure virtual machine sizes naming conventions](https://learn.microsoft.com/en-us/azure/virtual-machines/vm-naming-conventions)). `labAdmin` is the administrator account on the VM, and it's the user name you give Bastion in step 17. You paste your own public key instead of letting the portal generate a pair, so the matching private key is the one in your key vault from step 2.

    An availability zone is a separate group of datacenters inside a region, with its own power, cooling and networking ([What are availability zones?](https://learn.microsoft.com/en-us/azure/reliability/availability-zones-overview)). Choosing `Zone 1` puts this VM in that one zone. A zonal VM doesn't survive an outage of its own zone: to stay available you build separate resources in several zones, and you're responsible for configuring replication, traffic routing and failover between them. The two VMs and the load balancer from 4b are that design. The load balancer quickstart builds the same arrangement, two VMs in two zones behind one load balancer ([Quickstart: Create a public load balancer to load balance VMs by using the Azure portal](https://learn.microsoft.com/en-us/azure/load-balancer/quickstart-load-balancer-standard-public-portal)).

    With **Public inbound ports** `None`, the wizard adds no inbound rule, and the portal says all traffic from the internet is blocked by default. Web traffic arrives through the load balancer on port 80 and you administer the VM through Bastion on port 22. `frontend-nsg` already allows both (LAB01).

  - [ ] 13b. Disks

    ![The Disks tab with Encryption at host checked (A), OS disk type Premium SSD (B) and Delete with VM checked (C)](images/36-vm-disks.png)

    1. Select the **Disks** tab and leave every field on its default.
    2. Select **Next**.

    Verify that **OS disk type** shows `Premium SSD`.

  - [ ] 13c. Networking

    ![The Networking tab with Virtual network labuser001-vnet (A), Subnet frontend (B), Public IP None (C) and NIC network security group None (D)](images/37-vm-networking.png)

    1. Select the **Networking** tab.
    2. Open **Virtual network** (A) and choose `labuser${NNN}-vnet`. The form starts with `(new) vnet-centralus-1` and, after you pick `labuser${NNN}-vnet`, selects a new subnet, `(new) snet-centralus-4 - 10.0.3.0/24`.
    3. Open **Subnet** (B) and change it to `frontend - 10.0.0.0/24`.
    4. Open **Public IP** (C). It defaults to a new address: choose `None`.

    ![The Networking tab with NIC network security group None (A), the note that frontend-nsg is already associated with the subnet (B) and accelerated networking checked and greyed (C)](images/39-vm-nic-nsg-note.png)

    5. Check the **NIC network security group** (A). Once the subnet and public IP are set, the portal selects `None` and shows a message that the subnet is already associated with `frontend-nsg` (B). Leave it at `None`.

    ![The Networking tab scrolled to Load balancing with Azure load balancer (A), lb-labuser001 (B), be-web (C) and the orange warning about the network security group (D)](images/38-vm-networking-lb.png)

    6. Scroll to **Load balancing**. Set **Load balancing options** (A) to `Azure load balancer` (the default is `None`), **Select a load balancer** (B) to `lb-labuser${NNN}` and **Select a backend pool** (C) to `be-web`.
    7. The orange warning (D) asks you to update the port configuration on the network security group associated with the NIC. The NIC has none, and `frontend-nsg` on the subnet already allows the probe and port 80 from LAB01, so there's nothing to change.
    8. Select **Next**.

    Verify that **Select a backend pool** shows `be-web`.

    The VMs have no public IP. Visitors reach them through `fe-web`, and a VM in a backend pool doesn't need its own public IP address to be attached to a public load balancer ([Public IP addresses](https://learn.microsoft.com/en-us/azure/virtual-network/ip-services/public-ip-addresses)). Outbound traffic goes through the `out-web` rule from step 9. A VM placed in the backend pool of a Standard load balancer loses default outbound access ([Quickstart: Create a public load balancer to load balance VMs by using the Azure portal](https://learn.microsoft.com/en-us/azure/load-balancer/quickstart-load-balancer-standard-public-portal)), so without that rule the first boot couldn't reach the internet.

  - [ ] 13d. Management

    ![The Management tab scrolled to Identity with Enable system assigned managed identity checked (A)](images/40-vm-management.png)

    1. Select the **Management** tab, scroll to **Identity** and tick **Enable system assigned managed identity** (A).
    2. Leave the rest on the defaults and select **Next**.

    Verify that the identity checkbox is ticked.

    A managed identity is an identity in Microsoft Entra ID that Azure creates and manages for a resource, so code running on it can authenticate without credentials in the code ([Azure resource management fundamentals](https://learn.microsoft.com/en-us/entra/architecture/secure-resource-management)). A system-assigned identity belongs to one VM and shares its life cycle ([How managed identities for Azure resources work with Azure virtual machines](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/how-managed-identities-work-vm)).

    Code on the VM gets a token from the Instance Metadata Service, a REST API at `169.254.169.254` that only the VM itself can reach ([Azure Instance Metadata Service](https://learn.microsoft.com/en-us/azure/virtual-machines/instance-metadata-service)). The request names the service the token is for. For Azure Storage that's `https://storage.azure.com/` ([Authorize with Microsoft Entra ID](https://learn.microsoft.com/en-us/rest/api/storageservices/authorize-with-azure-active-directory)). The bootstrap script does this to download `web-init.sh`, and the web app does the same for Key Vault. What the identity may read is decided by the role assignments in step 15, and nothing secret is stored on the VM.

  - [ ] 13e. Monitoring

    ![The Monitoring tab with Boot diagnostics set to Enable with managed storage account (A) and Enable recommended alert rules unchecked (B)](images/41-vm-monitoring.png)

    1. Select the **Monitoring** tab and leave the defaults.
    2. Select **Next**.

    Verify that **Boot diagnostics** shows `Enable with managed storage account (recommended)`.

    You connect the VM to your workspace in step 16, after it exists.

  - [ ] 13f. Advanced

    ![The Advanced tab with the Custom data box filled with cloud-init text (A) and the helper text that custom data is processed by cloud-init (B)](images/42-vm-advanced-custom-data.png)

    The **Custom data** box takes the cloud-init file from `C:\labs\LAB04\assets`. The file holds two placeholder lines that you replace with your own names before you paste it.

    1. Select the **Advanced** tab.
    2. Open [cloud-init.yaml](assets/cloud-init.yaml) from `C:\labs\LAB04\assets` in a text editor such as Notepad. This is the whole file. The two lines under `/opt/lab/lab.env`, `STORAGE_ACCOUNT=` and `KEY_VAULT_NAME=`, are the only ones you change:

    ```yaml
    #cloud-config
    # LAB04 custom data. Replace the two values in lab.env with your own names, then paste the whole file into
    # Advanced > Custom data when you create each VM. Custom data is no place for secrets, so it holds only names.
    write_files:
      - path: /opt/lab/lab.env
        permissions: '0644'
        content: |
          STORAGE_ACCOUNT=stlabuser${NNN}${suffix} # REPLACE the two placeholders in this value with your lab user number and your suffix
          KEY_VAULT_NAME=kv-labuser${NNN}-${suffix} # REPLACE the two placeholders in this value with your lab user number and your suffix
      - path: /opt/lab/bootstrap.sh
        permissions: '0750'
        content: |
          #!/bin/bash
          . /opt/lab/lab.env
          # The VM identity has no role on the storage account until you assign it, so retry for up to 30 minutes.
          for i in $(seq 1 60); do
            TOKEN=$(curl -sf -H 'Metadata: true' 'http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://storage.azure.com/' | python3 -c 'import sys,json;print(json.load(sys.stdin)["access_token"])') &&
            curl -sf -H "Authorization: Bearer $TOKEN" -H 'x-ms-version: 2017-11-09' \
              "https://${STORAGE_ACCOUNT}.blob.core.windows.net/scripts/web-init.sh" -o /opt/lab/web-init.sh && break
            echo "attempt $i: web-init.sh is not readable yet, retrying in 30 s"
            sleep 30
          done
          [ -s /opt/lab/web-init.sh ] || { echo "web-init.sh was never downloaded"; exit 1; }
          sed -i 's/\r$//' /opt/lab/web-init.sh
          exec bash /opt/lab/web-init.sh
    runcmd:
      - [ bash, /opt/lab/bootstrap.sh ]
    ```

    3. In the text editor, replace the value on the `STORAGE_ACCOUNT=` line with your storage account name, `stlabuser${NNN}${suffix}`, and the value on the `KEY_VAULT_NAME=` line with your key vault name, `kv-labuser${NNN}-${suffix}`. The `${STORAGE_ACCOUNT}` in `bootstrap.sh` is a shell variable that the VM reads at run time: leave it as it is.
    4. Check the result. With the example values, the two lines read:

    ```text
    STORAGE_ACCOUNT=stlabuser001bmm1979
    KEY_VAULT_NAME=kv-labuser001-bmm1979
    ```

    Your lines show your own number and suffix. Your two lines must not contain `${NNN}` or `${suffix}` any more. The `# REPLACE ...` comment at the end of each line can stay.

    5. Select the whole file in the editor and copy it. Click in the **Custom data** box (A) and paste. The portal confirms that custom data on the selected image is processed by cloud-init (B).

    Verify that the first line of the box is `#cloud-config` and that your two names are in place.

    Custom data is passed to the VM at first startup, and cloud-init processes it by default. It can't exceed 64 KB, and Microsoft advises against storing sensitive data in it ([Custom data on Azure virtual machines](https://learn.microsoft.com/en-us/azure/virtual-machines/custom-data)). That's why this file holds two names and no secrets. cloud-init runs on first boot, after Azure has provisioned the resources ([cloud-init support for virtual machines in Azure](https://learn.microsoft.com/en-us/azure/virtual-machines/linux/using-cloud-init)). It doesn't wait for your custom data to finish before it tells the platform the VM is ready, and an error in the script isn't a fatal provisioning failure ([Custom data on Azure virtual machines](https://learn.microsoft.com/en-us/azure/virtual-machines/custom-data)). So the VM shows as created and running while the app is still being built, and a failed script doesn't fail the deployment. You check progress in step 17.

    The file writes two files and runs one. `lab.env` holds your storage account and key vault names. `bootstrap.sh` asks the VM's managed identity for a token for Azure Storage, downloads `web-init.sh` from the `scripts` container with it, and runs it. It uses a token because LAB02 turned off storage account key access, so Entra authorization is the only way to read the container. The VM has no role on the storage account until step 15, so the download fails with an authorization error until then. The script retries every 30 seconds for 30 minutes, then stops.

  - [ ] 13g. Tags, review and create

    ![The Tags tab with Name LabUser (A), Value LabUser001 (B) and Resource All resources selected (C)](images/43-vm-tags.png)

    1. Select the **Tags** tab. Pick the `LabUser` suggestion for **Name** (A), then enter your lab user name as **Value** (B):

    ```text
    ${LabUserXXX}
    ```

    2. Leave **Resource** (C) on `All resources selected`. Leave the second row empty and select **Review + create**.

    ![The Review + create tab scrolled to Networking and Management: the networking block with the load balancer lb-labuser001 and backend pool be-web (A) and System assigned managed identity On (B)](images/44-vm-review-networking.png)

    3. On **Review + create**, scroll to **Networking** and **Management**. Check that **Select a load balancer** is `lb-labuser${NNN}` and **Select a backend pool** is `be-web` (A), that **Public IP** is `None`, and that **System assigned managed identity** is `On` (B).

    ![The Review + create tab scrolled to Advanced with Cloud init Yes (A) and Boot diagnostics On (B)](images/45-vm-review-advanced.png)

    4. Scroll on to **Advanced** and check that **Cloud init** is `Yes` (A) and **Boot diagnostics** is `On` (B).
    5. This form has no **Validation passed** banner: **Create** is enabled when the form is valid. Select **Create**.

    ![The deployment page with Your deployment is complete (A) and Go to resource (B)](images/46-vm-deployment-complete.png)

    Verify that the page reads **Your deployment is complete** (A), then select **Go to resource** (B).

  - [ ] 13h. Check the VM

    ![The VM Overview with Location Central US (Zone 1) (A), Size (B), Primary NIC public IP shown as - (C), Virtual network/subnet labuser001-vnet/frontend (D) and the LabUser tag (E)](images/47-vm-overview.png)

    1. On the VM **Overview**, check **Essentials**: **Location** reads `Central US (Zone 1)` (A), **Primary NIC public IP** is `-` (C) and **Virtual network/subnet** is `labuser${NNN}-vnet/frontend` (D).

    ![The Network settings page with private IP 10.0.0.4 (A), no public IP (B), 1 load balancer (C) and the frontend-nsg rules Allow-LB-Probe and Allow-Web (D)](images/48-vm-network-settings.png)

    2. In the left menu, under **Networking**, select **Network settings**. The private IP address is `10.0.0.4` (A), the first one Azure hands out in `frontend`, because it reserves the first four addresses of every subnet (LAB01). The public IP address is `-` (B) and **Load balancers** is `1` (C). The inbound rules are those of `frontend-nsg`, attached to the subnet: `Allow-LB-Probe` and `Allow-Web` (D) are the rules that let the probe and the web traffic in.

    ![The Identity page, System assigned tab (A), Status On (B) and the Object (principal) ID (C)](images/49-vm-identity.png)

    3. In the left menu, under **Security**, select **Identity**. On the **System assigned** tab (A) **Status** is `On` (B). The **Object (principal) ID** (C) is the identity you assign roles to in step 15.

    Verify that **Status** is `Running` on the **Overview** and `On` under **Identity**.

---

- [ ] 14. Create `web${NNN}${suffix}z2` in zone 2

  ![The Basics tab of the second VM with the name web001bmm1979z2 (A), Availability zone Zone 2 (B) and Image Ubuntu Server 24.04 LTS (C)](images/50-vm2-basics.png)

  1. In the search box at the top of the portal, type `Virtual machines`, select **Virtual machines** under **Services**, then select **Create** > **Azure virtual machine**.
  2. Create the second VM with the same wizard as step 13. Only the name and the zone change. In **Virtual machine name** (A), type:

  ```text
  web${NNN}${suffix}z2
  ```

  3. Under **Availability options**, choose `Availability zone` and set **Availability zone** (B) to `Zone 2`.
  4. The wizard doesn't reliably carry your first VM's choices over, so go through every tab as you did in 13a to 13g and check each field before you select **Create**.
  5. Use the same public key line from `web${NNN}_rsa.pem.pub` on **Basics**, tick the system-assigned identity on **Management**, paste the same edited `cloud-init.yaml` on **Advanced** and add the `LabUser` tag on **Tags**.
  6. Select **Review + create**, check the summary as in 13g, then select **Create** and, when the deployment is complete, **Go to resource**.

  ![The Overview of web001bmm1979z2 with Location Central US (Zone 2) (A), no public IP (B) and labuser001-vnet/frontend (C)](images/51-vm2-overview.png)

  Verify that **Location** reads `Central US (Zone 2)` (A), that **Primary NIC public IP** is `-` (B) and that the subnet is `labuser${NNN}-vnet/frontend` (C).

---

- [ ] 15. Let both VM identities read Key Vault and Storage

  Both identities need to read secrets from the vault and the script from the container. A role assignment gives an identity a role on a scope, as you did for yourself in LAB02 and for the SQL VM in LAB03. Each role is assigned once, to both VMs.

  - [ ] 15a. Key Vault Secrets User on the key vault

    ![The Add role assignment page with Key Vault Secrets User typed in the role search (A) and the Key Vault Secrets User row (B)](images/52-kv-role-search.png)

    1. In the search box at the top of the portal, type `Key vaults`, select **Key vaults** under **Services**, then select `kv-labuser${NNN}-${suffix}`.
    2. In the left menu select **Access control (IAM)**. On the toolbar select **Add**, then **Add role assignment**. The **Add role assignment** page opens on the **Role** tab, on **Job function roles**.
    3. In the search box (A) type the role name, then select its row (B) and select **Next**:

    ```text
    Key Vault Secrets User
    ```

    ![The Select managed identities pane with the subscription (A), Managed identity Virtual machine (B), and web001bmm1979z1 and web001bmm1979z2 selected (C) above Select (D)](images/53-kv-select-vms.png)

    4. On **Members**, select `Managed identity` for **Assign access to** (the default is `User, group, or service principal`), then select **Select members**. The **Select managed identities** pane opens.
    5. In the pane choose your subscription (A) and set **Managed identity** to `Virtual machine` (B).
    6. Select `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` (C) by clicking each row, so that both appear under **Selected members**, and select **Select** (D). The list also shows other VMs in the subscription, so pick only your two.
    7. Back on **Members**, select **Review + assign**. Skip **Conditions**: it needs no change.

    ![The Review + assign tab with the role Key Vault Secrets User (A), the scope on the key vault (B), both VMs as members (C) and Review + assign (D)](images/54-kv-role-review.png)

    8. On the **Review + assign** tab, check that **Role** is `Key Vault Secrets User` (A), **Scope** ends in your key vault `kv-labuser${NNN}-${suffix}` (B), **Members** lists both VMs with the type `Virtual machine` (C), and **Condition** is `None`.
    9. Select **Review + assign** (D) again: the first selection only moved you to this tab.

    ![The role assignments of the key vault filtered by web001, showing Key Vault Secrets User for both VMs (B)](images/55-kv-role-assignments.png)

    10. On **Access control (IAM)**, open the **Role assignments** tab and type `web${NNN}` in the filter box (A).

    Verify that `Key Vault Secrets User` lists both `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` with the type `Managed identity` (B).

  - [ ] 15b. Storage Blob Data Reader on the storage account

    ![The Add role assignment page with Storage Blob Data Reader typed in the role search (A) and the result row (B)](images/56-sa-role-search.png)

    1. In the search box at the top of the portal, type `Storage accounts`, select **Storage accounts** under **Services**, then select `stlabuser${NNN}${suffix}`.
    2. In the left menu select **Access Control (IAM)**. On the toolbar select **Add**, then **Add role assignment**.
    3. On **Role**, search for the role, select its row (B) and select **Next**:

    ```text
    Storage Blob Data Reader
    ```

    ![The Select managed identities pane with both web VMs selected (A) above the Select button (B)](images/57-sa-select-vms.png)

    4. On **Members**, repeat the managed-identity selection from 15a: select `Managed identity` for **Assign access to**, select **Select members**, choose your subscription and **Managed identity** `Virtual machine`, tick both web VMs (A) and select **Select** (B).
    5. Back on **Members**, select **Review + assign**. Skip **Conditions**: it needs no change.

    ![The Review + assign tab with the role Storage Blob Data Reader (A), the scope on the storage account (B), both VMs (C) and Review + assign (D)](images/58-sa-role-review.png)

    6. On the **Review + assign** tab, check that **Role** is `Storage Blob Data Reader` (A), **Scope** ends in your storage account `stlabuser${NNN}${suffix}` (B), and **Members** lists both VMs (C). Select **Review + assign** (D) again.

    ![The role assignments of the storage account filtered by web001, showing Storage Blob Data Reader for both VMs (B)](images/59-sa-role-assignments.png)

    7. On **Access Control (IAM)**, open the **Role assignments** tab and type `web${NNN}` in the filter box (A).

    Verify that filtering by `web${NNN}` (A) lists `Storage Blob Data Reader` for both VMs (B).

  Key Vault Secrets User reads secret contents. It works only on key vaults that use the Azure RBAC permission model, which LAB02 set. Storage Blob Data Reader reads and lists Azure Storage containers and blobs ([Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)). Neither can write, which is all these VMs need. You assign both on the resource itself and not on the resource group, so these identities can't read anything else. Key access is off on the storage account (LAB02), so the token the VM presents is the only way in.

  The VMs started their bootstrap loop as soon as they booted, and it fails until the storage role applies. Within about 30 seconds of that, the next attempt downloads `web-init.sh` and the build starts. The app also needs the Key Vault role, and `systemd` restarts it every 10 seconds until it can read the secrets.

---

## 4d. Check the VMs and the load balancer

- [ ] 16. Enable VM Insights on both VMs

  ![The Monitor | Virtual Machines page on the Not monitored tab, with web001bmm1979z1 (A) and web001bmm1979z2 (B) each showing Not enabled and an Enable button](images/60-monitor-vm-list-not-enabled.png)

  1. In the search box at the top of the portal, type `Monitor`, then select **Monitor** under **Services**.
  2. In the left menu, under **Insights**, select **Virtual Machines**.
  3. Open the **Not monitored** tab and find your two web VMs in `lab-labuser${NNN}` (A, B). The list shows the group in lower case. Each row has its own **Enable** button. Select **Enable** on `web${NNN}${suffix}z1` first. The **Configure monitor** page opens on the **Capabilities** tab.

  ![Configure monitor for web001bmm1979z1 with OpenTelemetry metrics ticked (A), Classic log-based metrics unticked (B), the data collection rule msvmi-centralus-web001bmm1979z1 (C) and recommended alerts ticked (D)](images/61-vm-insights-config-default.png)

  ![Configure monitor with OpenTelemetry metrics unticked (A), Classic log-based metrics ticked with workspace law-labuser001-bmm1979 (B), the data collection rule (C) and recommended alerts unticked (D)](images/62-vm-insights-config-classic.png)

  4. On the **Capabilities** tab, make the same choices as in LAB03 step 19. Untick **OpenTelemetry metrics** (A), tick **[Classic] Log-based metrics** (B) and untick **Enable recommended alerts** (D). **Log Analytics workspace** is `law-labuser${NNN}-${suffix}` (Central US) by default, and **Data Collection Rule** (C) proposes `(New) msvmi-centralus-web${NNN}${suffix}z1`.

  ![Review + enable with OpenTelemetry metrics No (A), Log-based metrics (classic) Yes (B), workspace law-labuser001-bmm1979 (C), the data collection rule (D) and the Enable button (E)](images/63-vm-insights-review.png)

  5. Select **Review + enable**. Check that **OpenTelemetry metrics** reads `No` (A), **Log-based metrics (classic)** `Yes` (B), the workspace `law-labuser${NNN}-${suffix}` (C) and **Enable recommended alerts** `No`, then select **Enable** (E).
  6. Go back to **Monitor** > **Virtual Machines** and repeat actions 3 to 5 with the same choices for `web${NNN}${suffix}z2`. The rule name changes to `msvmi-centralus-web${NNN}${suffix}z2`.

  ![The Monitored tab listing sql001bmm1979, web001bmm1979z1 (A) and web001bmm1979z2 (B), each Enabled with its own msvmi data collection rule](images/64-monitor-vm-list-monitored.png)

  7. Select **Refresh**, then the **Monitored** tab.

  Verify that both web VMs show `Enabled` with their data collection rule (A, B), next to `sql${NNN}${suffix}` from LAB03.

  ![The Extensions + applications page of web001bmm1979z1 with AzureMonitorLinuxAgent, version 1.45.1, Provisioning succeeded (A)](images/65-vm-extensions.png)

  8. Open the VM `web${NNN}${suffix}z1`. In the left menu, under **Settings**, select **Extensions + applications**.

  Verify that `AzureMonitorLinuxAgent` shows `Provisioning succeeded` (A).

  VM Insights collects performance data from inside the VM. To do that you need the Azure Monitor Agent on the VM and a data collection rule, and VM Insights sets up both ([Monitor Azure Virtual Machines](https://learn.microsoft.com/en-us/azure/virtual-machines/monitor-vm)). Here that's the `AzureMonitorLinuxAgent` extension on each VM and one rule per VM, `msvmi-centralus-web${NNN}${suffix}z1` and `msvmi-centralus-web${NNN}${suffix}z2`, which routes the data to `law-labuser${NNN}-${suffix}`. It's the Linux counterpart of LAB03 step 19, and the extension name is the only difference you see in the wizard.

  The OpenTelemetry option sends metrics to a new Azure Monitor workspace, a different store from your Log Analytics workspace, so you pick the classic option, which writes to Log Analytics. Recommended alerts are off because LAB05 builds the alerting. The agent authenticates with a managed identity, either system-assigned or user-assigned ([Install and Manage the Azure Monitor Agent](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-manage)). These VMs use their system-assigned identity.

---

- [ ] 17. Connect with Bastion and check the build

  Connect to the VM through Azure Bastion with the private key from Key Vault.

  ![The Bastion connection pane on web001bmm1979z2 with the Authentication Type list open and Private Key from Azure Key Vault marked (A)](images/66-bastion-auth-list.png)

  1. In the search box at the top of the portal, type `Virtual machines`, select **Virtual machines** under **Services**, then select `web${NNN}${suffix}z1`.
  2. In the left menu, under **Connect**, select **Bastion**. You can also use **Connect** > **Connect via Bastion** on the VM **Overview**. Your Bastion is `labuser${NNN}-vnet-Bastion`.
  3. Open the **Authentication Type** list, which starts on `VM Password`, and select **Private Key from Azure Key Vault** (A).

  If you see a **VM Password** box under **Username**, **Authentication Type** is still on `VM Password`. Open the list and select `Private Key from Azure Key Vault`.

  ![The Select Key Vault Secret pane with the key vault kv-labuser001-bmm1979 (A), the secret web-ssh-private-key (B) and the Save button (C)](images/67-bastion-secret-picker.png)

  4. In **Username** type the user name from step 13:

  ```text
  labAdmin
  ```

  5. Under **Azure Key Vault Secret**, select the pencil button next to the box (the box shows `Select a Key Vault Secret`). The **Select Key Vault Secret** pane opens and shows your subscription.
  6. In the pane pick the vault `kv-labuser${NNN}-${suffix}` (A) and the secret `web-ssh-private-key` (B), then select **Save** (C).

  ![The Bastion connection pane with Authentication Type Private Key from Azure Key Vault (A), Username labAdmin (B), the Key Vault secret kv-labuser001-bmm1979/web-ssh-private-key (C) and the Connect button (D)](images/68-bastion-connect-filled.png)

  7. Check **Authentication Type** (A), **Username** (B) and **Azure Key Vault Secret** (C), then leave the optional **SSH Passphrase** empty (the key has no passphrase) and select **Connect** (D). The session opens in a new browser tab.

  Bastion opens an SSH session to the VM's private IP address from `AzureBastionSubnet`, and `Allow-Bastion-SSH` on `frontend-nsg` (LAB01) lets that through on port 22. It reads the private key from the secret you stored in step 2, which is why your lab user needed List and Get on the vault ([Create an SSH connection to a Linux VM using Azure Bastion](https://learn.microsoft.com/en-us/azure/bastion/bastion-connect-vm-ssh-linux)). The documentation calls the option SSH private key from Azure Key Vault. The key is the private half of the pair whose public half you gave the VM in step 13.

  ![The Bastion SSH terminal on web001bmm1979z1 with the Ubuntu welcome banner and the prompt labAdmin@web001bmm1979z1 (A)](images/69-terminal-prompt.png)

  Verify that the terminal shows the prompt `labAdmin@web${NNN}${suffix}z1:~$` (A). Then run each check below in this Bastion terminal.

  ![The terminal after running cloud-init status, with the command (A) and the output status: done (B)](images/70-cloud-init-status.png)

  8. Check that cloud-init has finished:

  ```bash
  cloud-init status
  ```

  Verify that the output is `status: done` (B). If it says `status: running`, the build is still going: wait a few minutes and run it again. The first build takes about four minutes after the storage role applies.

  ![The terminal after running systemctl is-active eshop nginx, with the command (A) and two lines reading active (B)](images/71-systemctl-active.png)

  9. Check the app and nginx:

  ```bash
  systemctl is-active eshop nginx
  ```

  Verify that both lines read `active` (B). The first is `eshop`, the `systemd` service that runs the store, and the second is nginx.

  ![The terminal after running curl -s localhost/whoami, with the command (A) and the output web001bmm1979z1 (B)](images/72-curl-whoami.png)

  10. Check which VM answers:

  ```bash
  curl -s localhost/whoami
  ```

  Verify that the output is the VM's own name, `web${NNN}${suffix}z1` (B). nginx on port 80 answers `/whoami` itself.

  If `cloud-init status` reports an error, or the retry loop from step 13f gave up because the roles of step 15 arrived late, read the log and run the bootstrap again:

  ```bash
  sudo tail -n 40 /var/log/cloud-init-output.log
  sudo bash /opt/lab/bootstrap.sh
  ```

  `web-init.sh` is safe to run twice. It stops the service before it publishes again.

  11. Repeat the connection and the three checks on the second VM: open `web${NNN}${suffix}z2` > **Bastion**, choose **Private Key from Azure Key Vault**, **Username** `labAdmin`, the same secret `kv-labuser${NNN}-${suffix}/web-ssh-private-key`, and select **Connect**. The prompt reads `labAdmin@web${NNN}${suffix}z2:~$`, and the output of the last command is `web${NNN}${suffix}z2`.

---

- [ ] 18. Browse the store through the load balancer

  Open the store through the load balancer's public address, `<load-balancer-IP>` from step 11. If you no longer have it, copy the **Public IP address** of `fe-web` from `lb-labuser${NNN}` > **Overview**. The store listens on HTTP only, so the address starts with `http://`. An `https://` address won't connect.

  ![The eShopOnWeb home page with the logo (A) and the first row of products from the database: .NET Bot Black Sweatshirt, .NET Black & White Mug and Prism White T-Shirt (B)](images/73-eshop-home-via-lb.png)

  1. Open a new browser tab and go to the home page, replacing `<load-balancer-IP>` with the copied address:

  ```text
  http://<load-balancer-IP>/
  ```

  Verify that the catalog shows 12 products over two pages (B). The product list comes from the `CatalogDb` database on `sql${NNN}${suffix}` that you loaded in LAB03, so a page full of products proves the whole path: load balancer, VM, Key Vault secret, SQL Server.

  ![The /whoami page showing web001bmm1979z2 (A)](images/74-whoami-via-lb.png)

  2. Open the `/whoami` page:

  ```text
  http://<load-balancer-IP>/whoami
  ```

  The page shows the name of the VM that answered (A). Reload a few times. The load balancer picks a VM per connection and a browser reuses its connection, so the name changes only now and then. The loop in action 4 opens a new connection per request.

  ![The /health page showing Healthy (A)](images/75-health-via-lb.png)

  3. Open the `/health` page:

  ```text
  http://<load-balancer-IP>/health
  ```

  Verify that the page reads `Healthy` (A). This is the path the load balancer probe uses.

  4. In PowerShell 7 on your lab desktop, count which VM answers 20 requests. Replace `<load-balancer-IP>` on the first line with your address:

  ```powershell
  $ip = '<load-balancer-IP>'
  1..20 | ForEach-Object { (curl.exe -s -I --max-time 6 http://$ip/ | Select-String '^X-Served-By').Line } | Group-Object | Select-Object Name, Count
  ```

  Verify that the output lists both `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` with a count each. They don't need to be equal. nginx adds the `X-Served-By` header to every response.

  ![The be-web backend pool with web001bmm1979z1 at 10.0.0.4 (A) and web001bmm1979z2 at 10.0.0.5 (B), used by rule-http-80 and out-web](images/76-lb-backend-pool-detail.png)

  5. Open `lb-labuser${NNN}`. In the left menu, under **Settings**, select **Backend pools**, then select `be-web`.

  Verify that it lists `web${NNN}${suffix}z1` at `10.0.0.4` (A) and `web${NNN}${suffix}z2` at `10.0.0.5` (B), and that the pool is used by `rule-http-80` and `out-web`.

---

- [ ] 19. Fail one VM and watch the load balancer react

  Stop nginx on one VM and watch the probe mark it down. Keep `<load-balancer-IP>` and a PowerShell window ready.

  ![The terminal showing the command sudo systemctl stop nginx (A) returning to the prompt](images/77-nginx-stop.png)

  1. Connect to `web${NNN}${suffix}z1` with Bastion as in step 17 and run:

  ```bash
  sudo systemctl stop nginx
  ```

  ![The terminal with systemctl is-active nginx (A) printing inactive (B)](images/78-nginx-inactive.png)

  2. Confirm that nginx is stopped:

  ```bash
  systemctl is-active nginx
  ```

  Verify that the output is `inactive` (B). Keep the Bastion tab open.

  3. Wait about a minute. In the portal, open `lb-labuser${NNN}`. In the left menu, under **Monitoring**, select **Metrics**.
  4. Set the chart to the `Health Probe Status` metric with `Avg` aggregation over the last 30 minutes, and apply splitting by `Backend IP Address`.

  ![The Health Probe Status chart split by Backend IP Address: the 10.0.0.4 line at 0 after the drop (A), the 10.0.0.5 line at 100 (B) and the legend (C)](images/79-lb-probe-down-chart.png)

  Verify that the line for `10.0.0.4` drops to `0` while `10.0.0.5` stays at `100`. The legend shows the average over the whole window (C), so `10.0.0.4` reads between 0 and 100. A value of `100` means the probe succeeds and `0` means it fails.

  ![The Load balancing rules page with the View details link in the Health status column of rule-http-80 (A)](images/80-lb-rules-health.png)

  ![The Load balancing rule health status pane: overall state 50% of instances are healthy (A), web001bmm1979z1 Down (B) and web001bmm1979z2 Up (C)](images/81-lb-rule-health-details.png)

  5. Open **Settings** > **Load balancing rules** and select **View details** (A) in the **Health status** column of `rule-http-80`. The pane reads `50% of instances are healthy` (A), lists `web${NNN}${suffix}z1` as `Down` (B) and `web${NNN}${suffix}z2` as `Up` (C). For the down instance it says `HTTP endpoint unreachable; meaning either an NSG rule blocking port or unhealthy app listening on port.`

  ![The /whoami page showing web001bmm1979z2 (A) while z1 is down](images/82-whoami-z1-down.png)

  6. In your browser, reload `http://<load-balancer-IP>/whoami` a few times, and run the PowerShell loop from step 18 again. Every answer comes from `web${NNN}${suffix}z2` (A). The store stays up.

  With one instance down, new TCP connections go to the remaining healthy instance. Established connections to the down instance continue ([Azure Load Balancer health probes](https://learn.microsoft.com/en-us/azure/load-balancer/load-balancer-custom-probe-overview)). The probe checks that the app answers on port 80, so stopping nginx fails it even though the VM is running and its NIC is still in the pool. **Health Probe Status** averages the probe results: `100` when probes succeed and `0` when they fail. The metric is sampled once a minute, so wait before you read it ([Troubleshoot Azure Load Balancer resource health and inbound availability problems](https://learn.microsoft.com/en-us/troubleshoot/azure/load-balancer/troubleshoot-rhc)).

  ![The terminal showing sudo systemctl start nginx (A)](images/83-nginx-start.png)

  7. In the Bastion tab, start nginx again:

  ```bash
  sudo systemctl start nginx
  ```

  ![The terminal with systemctl is-active nginx (A) printing active (B)](images/84-nginx-active.png)

  8. Confirm that nginx runs:

  ```bash
  systemctl is-active nginx
  ```

  Verify that the output is `active` (B). If your Bastion tab closed meanwhile, open a new session as in step 17 and run both commands.

  ![The Health Probe Status chart after recovery: the 10.0.0.4 line back at 100 (A) and the legend (B)](images/85-lb-probe-recovered-chart.png)

  9. Wait a minute or two and reload the chart.

  Verify that `10.0.0.4` is back at `100` (A). Run the PowerShell loop once more and check that both VMs answer again.

---

## Check your work

The resource group now also holds the load balancer `lb-labuser${NNN}`, its public IP, the two web VMs with their NICs and disks, and a data collection rule per VM. `http://<load-balancer-IP>/` shows the catalog, and the `/whoami` loop from step 18 answers from both `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2`.

[Lab guides](../LabGuides.md) | [Previous: LAB03 - SQL Server on a Windows VM](../LAB03/lab03.md) | [Next: LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts](../LAB05/lab05.md)

<!--
PROMPT (owner, kept verbatim):

> PROMPT: 4. Lab04: WebApp Layer
>    4a. Create Public Load Balancer
>
>    - Create Public Load-Balancer with PIP
>    - Configure Logging/Telementry to LAW
>
> 4b. Create VMs
>     - Create 2x Linux Ubuntu VMs
>     - Zonal deployment (resilency)
>     - System-Assigned Managed Identity -> Keyvault, Storage Account
>     - Create SSH Key in Keyvault
>     - Port 80
>     - HealthCheck -> point to sites /healthcheck
>     - Networking: [frontend] subnet
>     - Configure Logging/Telementry to LAW
>     - cloud-init to configure both VMs with required settings and deploy webapp
-->
