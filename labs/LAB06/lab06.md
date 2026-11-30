[Lab guides](../LabGuides.md) | [Previous: LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts](../LAB05/lab05.md)

# LAB06 - Azure SRE Agent: investigate and recover

You deploy an Azure SRE Agent, connect it to your workspace and your resource group, give it your recovery runbook, and let it fix two failures on its own: a web VM that's powered off and a SQL Server service that stops. You cause both failures yourself and watch the alerts from LAB05 reach the agent.

Azure SRE Agent is an AI agent that investigates incidents in your Azure environment and, depending on how you set it up, fixes them ([Overview of Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/overview)). Here is how the pieces fit. An alert rule from LAB05 fires in Azure Monitor, and the agent sees it through its Azure Monitor connection. A response plan decides which alerts the agent picks up and hands each one to a custom agent. Your custom agent has instructions, a set of tools and your runbook. It checks the resource, starts what stopped and verifies the result. The Azure roles you give the agent's identity limit what it can touch, and the plan's run mode decides whether it asks before acting. Steps 1 to 11 build those pieces, and steps 12 and 13 test them.

## Before you start

- [ ] Signed in to `https://portal.azure.com` as your lab user, `${LabUserXXX}@msftlabs.org`.
- [ ] LAB01 to LAB05 are complete. You need the three VMs running (`web${NNN}${suffix}z1`, `web${NNN}${suffix}z2` and `sql${NNN}${suffix}`), the load balancer `lb-labuser${NNN}`, the workspace `law-labuser${NNN}-${suffix}`, the action group `ag-labuser${NNN}` and the alert rules `alert-web-vm-off-labuser${NNN}` and `alert-sqlservice-labuser${NNN}` from LAB05.
- [ ] You have the runbook in `C:\labs\LAB06\assets` on your lab desktop: [vm-recovery-runbook.md](assets/vm-recovery-runbook.md). Step 8 has you fill in your own names before you upload it.
- [ ] You know your suffix from LAB02, and you have the VM password you set in LAB03. Step 13 uses it to connect to the SQL VM.
- [ ] Your browser can reach `*.azuresre.ai`, which the SRE Agent site needs ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)).
- [ ] PowerShell 7 is available on your lab desktop. Step 8 uses it to fill in the runbook.

Replace these placeholders with your own values wherever they appear:

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`     |

## Cost

The agent is billed from the moment you create it. It uses 4 Azure Agent Units (AAUs) per hour until you delete it, whether or not anyone uses it, and it uses more AAUs for the model tokens it consumes when it works ([Pricing and billing for Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/pricing-billing)). A customer new to SRE Agent gets the hourly charge waived for up to 30 days, and the work the agent does is still billed ([Evaluate Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/evaluate)).

---

## 6a. Create the agent

- [ ] 1. Open the SRE Agent site and start the wizard

  ![The Agents list in its empty state with the Create agent button (A)](images/01-sre-agents-list.png)

  1. Open a new browser tab and go to the SRE Agent site. This is a separate site from the Azure portal:

     ```text
     https://sre.azure.com
     ```

  2. If the site shows a landing page with **Sign in**, select **Sign in**. When it asks you to pick an account, choose `${LabUserXXX}@msftlabs.org`.
  3. A first visit shows an empty list with the heading **Create your first Azure SRE Agent**. Select **Create agent** (A).
  4. The **Create agent** wizard opens.

  Verify that the wizard shows the **Basics** step with the fields **Subscription**, **Resource group** and **Agent name**.

  You need **Owner**, or **Contributor** plus **User Access Administrator**, on the subscription or resource group where you create the agent. Those roles let the portal deploy the agent and make you its **SRE Agent Administrator** ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)). You're Owner on your resource group.

---

- [ ] 2. Fill in the basics

  ![The Basics step: Subscription and Resource group (A), Agent name (B), Region (C), Model provider (D) and Application Insights Create new (E)](images/02-sre-basics.png)

  Fill in the **Basics** step from top to bottom.

  1. Check that **Subscription** shows your subscription and **Resource group** shows `LAB-${LabUserXXX}` (A). Both are prefilled. Don't change them, and don't use the **Create new** link.
  2. Select **Agent name** (B) and type the name:

     ```text
     sre-labuser${NNN}
     ```

  3. Open the **Region** list (C) and select `Central US`.
  4. A **Model provider** group appears under the region. Leave `OpenAI` selected (D).
  5. Under **User-assigned managed identity** leave `Create new`. Under **Application Insights** leave `Create new` (E). The **Application Insights region** field fills itself with `Central US`. The form scrolls inside the dialog, so scroll down to see it.
  6. Select **Next**.

  Verify that the wizard moves to **Review + create**.

  The agent runs in the region you pick here and you can't change it later ([Evaluate Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/evaluate)). `Central US` matches the rest of the lab.

  The **Model provider** list appears only after you choose a region, and what it lists depends on your subscription and region. In Central US it shows `OpenAI` (marked Preferred), `Anthropic` and `Azure OpenAI`, with a cost multiplier next to each (`1x`, `3x` and `1x`). `OpenAI` is already selected. It's the preferred one and its multiplier is as low as any, so leave it. You can change the provider later in the agent's settings ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)). The provider sets the AAU rate for every token the agent uses ([Pricing and billing for Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/pricing-billing)).

  A managed identity is an identity that Azure creates for a resource so the resource can sign in to other Azure services without a password, and you give it access with Azure roles ([What is managed identities for Azure resources?](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)). The wizard creates one for the agent, and the agent uses it whenever it reads or changes your resources. You give that identity its roles in step 6.

  Application Insights is where the agent writes a record of what it does. `Create new` also creates a Log Analytics workspace for it, and the audit trail of every `az` command the agent runs lands in Application Insights ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up), [Execute mitigations in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/execute-mitigations)).

---

- [ ] 3. Review and create

  ![The Review + create step: the agent name and region (A), the subscription and resource group (B) and Create (C)](images/03-sre-review.png)

  1. On **Review + create**, check the **Agent details** (A, B): the agent name `sre-labuser${NNN}`, the region (shown in lower case as `centralus`), your subscription and the resource group `LAB-${LabUserXXX}`.
  2. Select **Create** (C). The wizard moves to **Deploy**.

  ![The Deploy step with Deployment succeeded (A) and Set up your agent (B)](images/04-sre-deployed.png)

  3. Wait for the green banner **Deployment succeeded** (A). **Set up your agent** stays disabled until then. The deployment takes two to five minutes ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)).
  4. Select **Set up your agent** (B). The agent's page opens.

  Verify that the page reads **Deployment succeeded** (A) before you select **Set up your agent**, and that the **Resource operations** list names your agent `sre-labuser${NNN}`, a managed identity and an Application Insights resource.

  The deployment creates two identities for the agent. The user-assigned one is the one you work with: you assign roles to it, and the agent uses it for your Azure resources. The system-assigned one is used by the agent's own infrastructure ([Agent identity in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/agent-identity)). The deployment also makes you **SRE Agent Administrator** on the agent ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)) and gives the user-assigned identity `Monitoring Contributor` on your resource group.

---

## 6b. Connect what the agent needs

- [ ] 4. Open the setup page

  ![The setup page, Quickstart tab, with the cards Code (A), Logs (B), Azure resources (C) and Incidents (D)](images/05-sre-setup-quickstart.png)

  1. You're on the agent's setup page, opened by **Set up your agent** in step 3. If you closed it, go to `https://sre.azure.com`, select your agent `sre-labuser${NNN}` in the **Agents** list and select **Complete setup** in the status strip at the top of the chat page.
  2. Stay on **Quickstart** (the other tab, **Full setup**, adds knowledge files). Its four cards are **Code** (A), **Logs** (B), **Azure resources** (C) and **Incidents** (D).
  3. Leave **Code** alone. Steps 5 and 6 use **Logs** and **Azure resources**. Step 7 connects the incident platform from the agent's **Incidents** page, not from this card.

  Verify that you see the four cards and the buttons **Help and support** (left) and **Done and go to agent** (right) at the bottom.

  Each card gives the agent a different kind of knowledge about your environment. **Code** connects GitHub, Azure DevOps or GitLab repositories, so the agent can trace a failure to a line of source. **Logs** connects telemetry, so it can see what happened in production. **Azure resources** sets which resource groups, subscriptions or management groups it can inspect and act on. **Incidents** connects the platform that sends it alerts, so it starts work without being asked. Knowledge files, such as your runbook, are the fifth kind, and they're on the **Full setup** tab ([Complete setup for Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/complete-setup)). You can add sources in any order and at any time.

---

- [ ] 5. Connect your workspace

  ![The Configure logging provider dialog with the Name (A), the Resource group (B) and the workspace list (C)](images/06-sre-logs-provider.png)

  1. On the **Logs** card (B in the previous image), select the blue **+** button. The **Configure logging provider** wizard opens.
  2. Select **Log Analytics Workspace**, then **Next**. The next page is titled **Set up Log Analytics connector**.
  3. Select **Name** (A) and type the connector name:

     ```text
     law-labuser${NNN}
     ```

  4. Open **Resource group** (B) and select your group. It's the only one listed, and the portal shows it in lower case, `lab-labuser${NNN}`.
  5. Open **Log Analytics workspace** (C), which is disabled until you choose the resource group. The list holds two workspaces: yours, `law-labuser${NNN}-${suffix}`, and the one the agent wizard created in step 2, with a generated name that starts with `workspace`. Pick yours.
  6. Leave **Managed identity** as prefilled. It's the agent's identity, `sre-labuser${NNN}-<random>`, and the connector uses it to read the workspace. Select **Next**.
  7. On **Review + add**, check the connector's name and workspace, then select **Add connector**.

  ![The setup page with the Logs card showing 1 log provider (A) and the toast for the connector (B)](images/07-sre-logs-added.png)

  Verify that the **Logs** card shows `1 log provider` with a green check (A) and that a toast says the connector `law-labuser${NNN}` was created successfully (B).

  A connector links the agent to a data source or service. The agent can already query any Log Analytics workspace its identity can read, so the connector isn't what makes the queries possible. It tells the agent which workspace holds your data and adds that workspace to the context the agent carries into every investigation ([Connectors in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/connectors)). When you save a Log Analytics or Application Insights connector, the portal assigns **Log Analytics Reader** and **Monitoring Reader** to the agent's managed identity ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)). The agent can now query the tables you filled in LAB05, such as `InsightsMetrics`, `Event` and `Syslog`, with KQL.

---

- [ ] 6. Give the agent access to your resource group

  1. On the **Azure resources** card (C in the step 4 image), select the blue **+** button (it's labelled **Add resources**). The **Add Azure resources** dialog opens.
  2. Select the **Resource group** card (the others are **Management group** and **Subscription**), then **Next**.
  3. The next page is **Add resource groups**. It lists only resource groups where you hold the Owner or User Access Administrator role, because the portal needs one of those roles to grant the agent access. Tick the row `LAB-${LabUserXXX}` (it shows `Central US`). The counter reads `1 selected`. Select **Next**.

  ![The permissions step: the choice between Reader and Privileged (A), the roles to be granted (B) and Add resource group (C)](images/08-sre-permissions.png)

  4. The next page is **View agent permissions**. Under **Permission level**, `Reader` is selected by default. Reader gives the agent core monitoring roles plus reader roles for the resource types in the group, and the agent asks for temporary elevation when it needs to act. Privileged adds contributor roles for those resource types, so the agent can take approved actions directly ([Agent permissions in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/permissions)).
  5. Select `Privileged` (A). With `Reader`, an unattended agent that needs to restart something has to ask an SRE Agent Administrator to authorize the action with their own permissions, so it would wait for a person ([Agent permissions in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/permissions)). `Privileged` lets it start a VM or a service on its own.
  6. Under **Roles to be granted** (B), `Reader` lists four roles (`Reader`, `Monitoring Reader`, `Log Analytics Reader`, `Storage Blob Data Reader`) and the footer reads `Needs assignment (4)`. `Privileged` lists seven (`Reader`, `Monitoring Reader`, `Log Analytics Reader`, `Application Insights Component Contributor`, `Log Analytics Contributor`, `Virtual Machine Contributor` and `Storage Account Contributor`) and the footer reads `Already granted (0)` and `Needs assignment (7)`. The list scrolls inside the dialog.
  7. Select **Add resource group** (C). The button changes to `Granting permissions...` and a notification reads `Role assignments granted successfully`. The dialog closes and the **Azure resources** card shows `Adding resources...`.

  ![The setup page with the Azure resources card showing 1 resource group added (A) and Done and go to agent (B)](images/09-sre-resources-added.png)

  8. Wait until the card reads `1 resource group added` (A), then select **Done and go to agent** (B). The agent opens on a chat page. If a product tour appears over the sidebar, select **Skip**.

  Verify that the card reads `1 resource group added` (A) with a green check. Role assignments can take a few minutes, so wait if the card still reads `Adding resources...`.

  To see what the agent got, search the portal for `Resource groups`, open `LAB-${LabUserXXX}`, select **Access control (IAM)** > **Role assignments** and filter by `sre-labuser${NNN}`. The agent's identity holds `Monitoring Contributor` (from the deployment), `Reader`, `Monitoring Reader`, `Log Analytics Reader`, `Log Analytics Contributor`, `Application Insights Component Contributor`, `Virtual Machine Contributor` and `Storage Account Contributor`, all on your resource group. `Virtual Machine Contributor` is the role that covers the VMs the agent restarts in steps 12 and 13.

  You can remove a resource group from the **Azure resources** card later, but you can't remove individual permissions, only a whole resource group ([Agent permissions in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/permissions)). A resource group is the scope to start with. Choose a subscription or management group only when the agent needs access to more than one resource group ([Create and set up Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/create-and-set-up)).

  An agent normally also gets **Monitoring Contributor** at subscription scope, so it can acknowledge and close Azure Monitor alerts ([Agent permissions in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/permissions)). You're Owner on one resource group only, so you can't grant a role on the subscription. Step 7 shows what that means for you.

---

## 6c. Route the alerts to the agent

- [ ] 7. Connect Azure Monitor as the incident platform

  ![The Connect incident platform dialog with the Azure Monitor card (A) and Save (B)](images/15-sre-azure-monitor.png)

  1. In the agent's left sidebar, select **Incidents**. With no platform connected the page shows `Get started with incident management` and the button **Connect an incident platform**.
  2. Select **Connect an incident platform**. The **Connect incident platform** dialog opens.
  3. Under **Choose platform**, select `Azure Monitor` (A). The default is `PagerDuty`.
  4. **Platform details** reads `Azure Monitor will be configured automatically based on your agent's scope`. There are no other fields.
  5. Select **Save** (B). It takes 20 to 30 seconds.

  Verify that the **Incidents** page shows a green check and `Azure Monitor is connected` at the top right. The page now has an **Alert status** group (**New**, **Acknowledged**) next to the **Agent status** group, and an empty state, `Add a response plan to automate incident handling`, with the button **Add a response plan**.

  ![The Incidents page with the banner about the Monitoring Contributor role at subscription scope (A) and its button (B)](images/16-sre-incidents-banner.png)

  6. Look at the top of the page. An orange banner reads `The agent's managed identity does not have the Monitoring Contributor role at subscription scope. Azure Monitor Alerts won't be processed by the agent without this role.` (A). The banner's buttons are **Assign Monitoring Contributor role** (B) and **Mute for this session**. Don't select **Assign Monitoring Contributor role**. It grants the role on the subscription, which you can't do.

  An incident platform is the system that sends the agent its alerts. The LAB05 alert rules live in Azure Monitor, so that's the platform you connect. Only one incident platform is active at a time, and connecting a new one disconnects the current one ([Complete setup for Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/complete-setup)).

  Once connected, the agent scans Azure Monitor for new alerts every minute with its managed identity and starts an investigation for each one. Repeated firings of the same alert rule merge into one investigation thread. The severities map as Sev0 `Critical`, Sev1 `Error`, Sev2 `Warning`, Sev3 `Informational` and Sev4 `Verbose`, which matters when you filter response plans in step 10 ([Azure Monitor alerts in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/azure-monitor-alerts)).

  If alerts don't appear, the first thing to check is that the agent's identity holds `Monitoring Contributor` on the subscription. That's what the banner is about ([Azure Monitor alerts in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/azure-monitor-alerts)). You're Owner on your resource group only and the role has to go on the subscription, so your instructor assigns it, once per agent. Send the instructor the name of the agent's identity, `sre-labuser${NNN}-<random>` in `LAB-${LabUserXXX}`, so they can look up its principal ID. To give them the principal ID yourself, run this in PowerShell 7 after `az login` as `${LabUserXXX}@msftlabs.org`. The output has one row whose name starts with `sre-labuser${NNN}-`:

  ```powershell
  $LabUserXXX = "LabUser001"   # replace with your values
  $NNN = "001"                 # replace with your values
  az identity list -g "LAB-${LabUserXXX}" --query "[?starts_with(name, 'sre-labuser${NNN}-')].{name:name, principalId:principalId}" -o table
  ```

  The instructor needs a role at subscription level that can assign roles, and runs:

  ```powershell
  az role assignment create --assignee-object-id <principal-id-of-the-agent-identity> --assignee-principal-type ServicePrincipal --role "Monitoring Contributor" --scope /subscriptions/<subscription-id>
  ```

  Verify that the banner is gone after the instructor has run the command and you reload the page. The agent identity then holds `Monitoring Contributor` at subscription scope next to the resource group roles from step 6.

  If the banner is still there after you reload, the role isn't on the subscription yet. The identity already holds `Monitoring Contributor` on your resource group from the deployment, so you can carry on with steps 8 to 11 while you wait for the instructor.

---

- [ ] 8. Give it the runbook

  **8a. Fill in your own names in the runbook**

  The agent reads the runbook as written, and it names your resource group, VMs, load balancer and workspace. The file in `assets` still has the three placeholders from **Before you start**, and an agent that read them would look for resources that don't exist, so the copy you upload must hold your names.

  1. Open **PowerShell 7** on your lab desktop.
  2. In the block below, replace the values on the first three lines with your own. The `$source` line already points at the file in `C:\labs\LAB06\assets`.
  3. Run the block. It reads the file, removes the comment at the top, replaces each placeholder with your value and saves the result as `vm-recovery-runbook.md` in your **Documents** folder. The file in `assets` stays unchanged.

     ```powershell
     $LabUserXXX = "LabUser001"   # replace with your values
     $NNN = "001"                 # replace with your values
     $suffix = "bmm1979"          # replace with your values
     $source = "C:\labs\LAB06\assets\vm-recovery-runbook.md"
     $target = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "vm-recovery-runbook.md"

     (Get-Content -Raw -Path $source) `
         -replace '(?s)<!--.*?-->\s*', '' `
         -replace '\$\{LabUserXXX\}', $LabUserXXX `
         -replace '\$\{NNN\}', $NNN `
         -replace '\$\{suffix\}', $suffix |
         Set-Content -Path $target -Encoding utf8

     Select-String -Path $target -Pattern '\$\{(LabUserXXX|NNN|suffix)\}'
     Select-String -Path $target -Pattern '^\| (Resource group|Web VMs|Load balancer|SQL VM|Workspace) ' | ForEach-Object { $_.Line }
     ```

  4. Read the output. The first `Select-String` must print nothing: it searches for any placeholder left in your copy. The second prints the rows of the **Environment** table with your names. With the example values it reads:

     ```text
     | Resource group       | `LAB-LabUser001`                                                      |
     | Web VMs              | `web001bmm1979z1` (zone 1) and `web001bmm1979z2` (zone 2), Ubuntu 24.04 |
     | Load balancer        | `lb-labuser001`, probe `probe-health` (HTTP 80, path `/health`)       |
     | SQL VM               | `sql001bmm1979`, Windows Server, SQL Server 2025 Developer          |
     | Workspace            | `law-labuser001-bmm1979`                                            |
     ```

  You can also edit the file by hand: open it in a text editor, use find and replace for each of the three placeholders, and save it as `vm-recovery-runbook.md` in your **Documents** folder.

  Verify that the copy in your **Documents** folder has no `${...}` placeholder left and that the **Environment** table holds your names.

  **8b. Upload your copy as a knowledge file**

  ![The Knowledge sources list with vm-recovery-runbook.md, Indexed (A)](images/17-sre-knowledge-indexed.png)

  1. In the agent's left sidebar, select **Build + configure**. A second sidebar opens with the groups **Context**, **Extensions** and **Monitor**.
  2. Under **Context**, select **Knowledge sources**.
  3. Select **Add file**. The dialog says `Each file can be up to 16 MB, with a maximum of 100 MB per upload.`
  4. Select **browse for files**. In the file chooser open your **Documents** folder and select `vm-recovery-runbook.md`, your edited copy. Don't pick the original from `assets`, which still holds the placeholders. The dialog lists `Files (1)` with the row `vm-recovery-runbook.md`.
  5. Select **Add file**. The dialog closes.

  Verify that the grid, with the columns **Name**, **Status**, **Type** and **Last modified**, shows the row `vm-recovery-runbook.md` with `Indexed` (A), the type `File` and a **Last modified** time. Indexing takes about 15 seconds.

  A runbook is a written procedure for a known failure. Uploaded as a knowledge file, it becomes something the agent searches whenever a question or an incident is relevant, so it follows your procedure instead of a generic one ([Complete setup for Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/complete-setup)). `Indexed` means the portal has processed the file for semantic search, which finds text by meaning and not by exact words ([Upload knowledge documents in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/upload-knowledge-document)). This runbook names your resources, the two failures and the commands for each: start the VM and check `nginx`, `eshop` and `/health`, or start `MSSQLSERVER` and `SQLSERVERAGENT` with `az vm run-command invoke`. It also says what the agent must not do.

  **8c. Check that the agent can use it**

  ![A new chat: the question about the runbook (A) and the answer that quotes its SQL steps (B), with the source (C)](images/41-sre-runbook-answer.png)

  1. In the agent's left sidebar (select the back arrow at the top of the **Build + configure** sidebar if you're still in it), select **New chat**. The chat page shows the box `Ask a question or enter a slash(/) to use a command`.
  2. Select the box, paste this question (A) and press **Enter** or select the blue send arrow:

     ```text
     What does the runbook vm-recovery-runbook.md say to do when the SQL Server service is stopped?
     ```

  3. Wait about 35 seconds. The thread shows `Searching for specific file`, a `memory_search` skill and two **View Memory Search Results** cards, each `1 relevant items found • 1 documents`, with the source `knowledge_vm-recovery-runbook.md.md` (C).

  Verify that the answer cites the knowledge file and quotes the steps (B): confirm the VM is running, check `MSSQLSERVER` and `SQLSERVERAGENT`, start them, verify that `MSSQLSERVER` is `Running` and that a web VM's local `/health` returns 200. The default agent finds the file because it searches its memory, where the file is indexed ([Memory and knowledge in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/memory)). The custom agent gets the same ability in step 9.

---

- [ ] 9. Create the custom agent

  A custom agent is a specialist agent with its own instructions and tools. You can call one on demand with `/agent` in chat, and a response plan can route incidents to one automatically ([Custom agents in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/sub-agents)). You create one here for recovery, and step 10 points two response plans at it.

  ![The Create a custom agent form with the name vm-recovery (A) and the instructions (B)](images/18-sre-custom-agent-form.png)

  1. In the agent's left sidebar, select **Build + configure**. It opens on **Agent Canvas**. The toolbar has a **+ Create** split button.
  2. Open the arrow on **Create** and select **Custom agent**.
  3. The **Create a custom agent** dialog opens with the tabs **Form** (selected) and **YAML**. Stay on **Form**. **Create** is disabled until the name and the instructions are filled in.

  4. Select **Custom agent name** (A) and type the name:

     ```text
     vm-recovery
     ```

  5. Copy this text into a text editor and replace `${LabUserXXX}`, `${NNN}` and `${suffix}` with your values:

     ```text
     You recover the lab workloads in resource group LAB-${LabUserXXX}. Follow the uploaded runbook vm-recovery-runbook.md. When an alert says a web VM was powered off, start it and verify nginx, eshop and the /health page. When an alert says the SQL Server service stopped, start MSSQLSERVER and SQLSERVERAGENT on sql${NNN}${suffix} with az vm run-command, verify the service is Running and that /health on a web VM returns 200. Only start things that stopped. Never delete, resize, or change network, identity or access settings. End with a short summary: what fired, what you found, what you changed, and the result of the verification.
     ```

  6. Select the finished paragraph and copy it. With the example values it starts `You recover the lab workloads in resource group LAB-LabUser001.` and names `sql001bmm1979` in the SQL sentence.
  7. Select the **Instructions** box (B) and paste. Don't use **Refine with AI** or **View AI suggestions**, which enable once the box has text: the text is what the lab tests.

  The form also has **Skills** and **Hooks**, and you leave both alone. A skill is a written procedure the agent loads when it's relevant to the question, and the custom agent inherits the global ones: **Skills** reads `By default, this agent inherits 37 global skills` ([Skills in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/skills)). Step 14 explains hooks. **Tools** reads that the agent inherits 56 global tools, and once you choose tools, only your choices apply.

  A tool is something the agent can call, such as running an Azure CLI command or querying a workspace. You pick the tools next, and for two of them you also decide whether the agent may run them without asking.

  ![The Choose tools panel with the Permission toggle set to Allow on RunAzCliReadCommands and RunAzCliWriteCommands (A)](images/19-sre-custom-agent-tools.png)

  8. Under **Tools**, select **Choose tools**. A **Choose tools** panel opens on the right, inside the dialog. The built-in tools are in collapsed groups. Select a group's name, or the chevron to its left, to expand it. Don't use the panel's **Search** box: it can close the dialog and lose your choices.
  9. Tick these eight tools. Each ticked tool gets a **Permission** toggle with two options, `Default` (pressed) and `Allow`. Set **Permission** to `Allow` on the first two (A) and leave the rest on `Default`:

     1. `RunAzCliReadCommands` (**Azure Operation**), `Allow`. It reads VM state and runs read commands.
     2. `RunAzCliWriteCommands` (**Azure Operation**), `Allow`. It runs `az vm start` and `az vm run-command invoke`.
     3. `QueryLogAnalyticsByWorkspaceId` (**Log Query**). It queries your workspace.
     4. `QueryLogAnalyticsByResourceId` (**Log Query**). It queries by resource.
     5. `system-mcp-monitor_monitor_activitylog_list` (**system-mcp-monitor**). It reads the activity log, so the agent can see who stopped a VM.
     6. `system-mcp-monitor_monitor_workspace_log_query` (**system-mcp-monitor**). It runs workspace log queries.
     7. `SearchMemory` (**Knowledge Base**). It finds the runbook you uploaded.
     8. `SearchIncidentKnowledge` (**Knowledge Base**). It finds earlier incidents.

  ![SearchIncidentKnowledge and SearchMemory ticked in the Knowledge Base group (A)](images/20-sre-tools-picker.png)

  10. The two knowledge tools sit in the **Knowledge Base** group (A). Leave every other tool unticked, including `UploadKnowledgeDocument` and `PowerOnVirtualMachine`.
  11. Select **Close panel**. The **Tools** section shows eight chips and a **Clear all** link.
  12. Leave **Skills** and **Hooks** as they are. Select **Create**.

  ![The Agent Canvas with the vm-recovery node, Autonomous, the tools count and the Knowledge Base chip (A)](images/21-sre-agent-canvas.png)

  13. The dialog closes after about five seconds and the **Agent Canvas** shows a card `vm-recovery`.

  Verify that the canvas shows a node `vm-recovery` with `Autonomous`, `Tools · 8` and the chip `Knowledge Base Enabled` (A).

  `Default` takes the tool's global permission, and the global permission of `RunAzCliWriteCommands` is `Ask`, which step 11 shows. `Ask` pauses the agent for approval in Review mode and approves automatically in Autonomous mode, and `Allow` runs the tool immediately in both ([Tool access policies in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/tool-access-policies)). In a first test with `Default`, an unattended `az vm run-command invoke` was rejected, marked as medium risk, with `User input cannot be requested from this execution until permission bubbling is supported`. With `Allow` on the write tool, the agent never has to wait for a person. The toggle has no `Ask` or `Deny` option because only the global scope can deny a tool.

  `SearchMemory` is what lets the custom agent find `vm-recovery-runbook.md`. In a test without the knowledge tools, the investigation record said the file was absent from the attached workspace.

  The agent can run any `az` command its identity is allowed to run. Delete and remove commands are blocked and return an error that points to the portal, and all `az keyvault` commands are blocked ([Execute mitigations in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/execute-mitigations)). The agent also checks for Azure management locks before it modifies a resource. Write commands only work where the identity holds a role that allows them, which is why step 6 mattered.

---

- [ ] 10. Create the two response plans

  A response plan decides which alerts the agent picks up, which custom agent handles them, and whether the agent acts on its own ([Create an incident response plan in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/response-plan)).

  **10a. Create `rp-web-vm-off`**

  ![The Create incident response plan dialog with the name (A), Severity (B), Title contains (C) and the response subagent vm-recovery (D)](images/22-sre-response-plan-filled.png)

  1. Open **Build + configure** > **Agent Canvas**. The `vm-recovery` node has a **+** on its left side (tooltip `Connect to trigger, task, or custom agent`). Select it.
  2. In the menu, select **Add incident response plan**. The same dialog is under **Incidents** > **Triggers & response plans** > **Create a response plan**, but there you pick the response subagent yourself.
  3. The **Create incident response plan** dialog opens.
  4. Select **Incident response plan name** (A) and type the name:

     ```text
     rp-web-vm-off
     ```

  5. Open **Severity** (B) and tick `All severity`, which ticks `Sev0` to `Sev4`. The field reads `All severity`.
  6. Select **Title contains** (C) and type:

     ```text
     alert-web-vm-off
     ```

  7. Leave **Title does not contain** empty. Check that **Response subagent** (D) reads `vm-recovery`. It's preselected because you opened the dialog from that node.

  The activity log alert from LAB05 has no severity field, and the portal lists it as `4 - Verbose`, so this plan takes every severity. The title filter matches part of the alert's title, so `alert-web-vm-off` matches the rule `alert-web-vm-off-labuser${NNN}` ([Create an incident response plan in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/response-plan)). You make two plans, one per alert rule, and both hand off to the same custom agent because one runbook covers both failures.

  ![The autonomy section: Autonomous (Default) (A) and the cooldown with Enable ticked and 3 hours (B)](images/23-sre-plan-autonomy.png)

  8. Scroll to **Agent autonomy level**. Leave `Autonomous (Default)` selected (A): `The fully autonomous mode. With the required permissions, the agent analyzes incidents and independently performs mitigation or resource modifications.` `Review` is the other choice: `The semiautonomous mode. The agent diagnoses incidents, then mitigates or modifies resources only after its proposed actions are reviewed and approved.`
  9. Below it, **Alert reinvestigation cooldown** (B) reads `Skips reinvestigation only when the same response plan has an investigation that began within the cooldown period, saving costs.` **Enable** is ticked and **Cooldown time** is `3` hours. Leave both. Step 12 turns it off for `rp-web-vm-off`.

  The run mode decides whether the agent asks before it acts. In Review, the agent diagnoses and proposes Azure operations, and an administrator approves or denies them. In Autonomous, it carries them out immediately and reports what it did. You set the mode on each response plan, so the same agent can be cautious on one plan and autonomous on another. The mode only controls asking. What the agent can reach still comes from the roles on its identity, and it needs both ([Run modes in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/run-modes)). The cooldown is separate: within it, recurring firings of the same alert rule merge into the existing thread and the same plan doesn't investigate again.

  ![The Autonomous mode acknowledgement with its four points (A)](images/24-sre-autonomous-ack.png)

  10. Select the **(i)** next to `Autonomous (Default)`. The **Autonomous mode acknowledgement** says that you preapprove the agent to act within the boundaries you define, that you control its tools and the role assignments of its identity, that the model is probabilistic and can produce unexpected results, and that you're responsible for the actions it takes within its permissions (A). It's not a confirmation prompt. Select **Close**.
  11. Select **Next**. **Incidents preview** reads `These incidents match your filter criteria and are shown only to help validate the filter.` Its **Time range** is `Last 7 days` by default, and the grid is empty because nothing has fired yet.
  12. Select **Create**. The dialog closes after five to ten seconds.

  Verify that the canvas shows a node `rp-web-vm-off`, labelled `Incident response plan` with a green **On** badge, with a line into `vm-recovery`.

  Review is the recommended mode for production incidents and Autonomous for staging and development. You can start in Review and move a plan to Autonomous once you approve the same pattern every time ([Run modes in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/run-modes)). This is a lab and you want to see the agent act, so you choose Autonomous. It still can't go beyond the roles you gave its identity in step 6.

  **10b. Create `rp-sqlservice`**

  Create the second plan the same way as 10a, from the **+** on the left of the `vm-recovery` node. Only the name, the severity and the title filter change.

  1. Type the name:

     ```text
     rp-sqlservice
     ```

  2. Open **Severity** and tick only `Sev1`. The field reads `Sev1`. The `4 - Verbose` activity log alert doesn't match it, and the SQL alert is a `1 - Error` log alert, which is `Sev1`.
  3. In **Title contains** type:

     ```text
     alert-sqlservice
     ```

  4. Leave **Title does not contain** empty, and leave the response subagent (`vm-recovery`), the autonomy level and the cooldown as they are. Select **Next**, then **Create**.

  Verify that the canvas now shows two plan nodes, `rp-sqlservice` and `rp-web-vm-off`, each with a green **On** badge and a line into `vm-recovery`.

  **10c. Check both plans in the grid**

  ![The Triggers and response plans grid with rp-sqlservice and rp-web-vm-off, both On, subagent vm-recovery, Autonomous (A)](images/26-sre-plans-grid.png)

  1. In the agent's left sidebar, select **Incidents**, then the tab **Triggers & response plans**. It reads `Define response plans that automatically route incidents to specialized agents based on severity, service, and type.`

  Verify that both plans are listed with the status `On`, the custom agent `vm-recovery` and the autonomy level `Autonomous` (A). `rp-sqlservice` shows `Sev1`, and `rp-web-vm-off` shows `All`.

---

- [ ] 11. See where the tool rules live

  ![The Tools page with the global Permission of each tool: RunAzCliReadCommands (A), RunAzCliWriteCommands (B), Allow on the read tool (C) and Ask on the write tool (D)](images/40-sre-tools-global.png)

  This step only looks. You change nothing here. It shows where the rules for tools live, so you know what `Allow` in step 9 overrode.

  1. In the agent's left sidebar, select **Build + configure**. In the second sidebar, under **Extensions**, select **Tools**.
  2. The page reads `All built-in tools are available by default. The agent uses them to read logs, query data, run tests, and more.` A counter reads `37/54 active tools`.
  3. Find `RunAzCliReadCommands` (A) and `RunAzCliWriteCommands` (B) in the **Azure Operation** rows. Each row has an **On**/**Off** switch and a **Permission** choice with `Allow`, `Ask` and `Deny`. `RunAzCliReadCommands` is `Allow` (C) and `RunAzCliWriteCommands` is `Ask` (D). The footer buttons **Save changes**, **Undo changes** and **Reset to default** stay disabled: don't touch them.

  Verify that the write tool reads `Ask` and the read tool reads `Allow`. This is why step 9 set the write tool to `Allow` for `vm-recovery`: every other agent keeps `Ask`.

  An info note on the page reads `Permissions shown use the global Review mode and each tool's default or exact override. Advanced rules may affect actual calls. In Autonomous mode, Ask is treated as Allow. Individual threads may use a different mode.` A first test with `Default` on `vm-recovery` was still rejected (step 9), so the lab sets `Allow` explicitly.

  ![The Advanced permissions page under Tools with the rules area (A)](images/27-sre-advanced-permissions.png)

  4. Select the tab **Advanced permissions** (A). Its three sections, **Allow**, **Ask** and **Deny**, are all empty. The **Advanced permissions guide** panel on the right reads `Matching is case-insensitive. Allow rules override Ask rules; Deny rules override both.`
  5. Don't add any rules.

  Verify that the three sections are empty.

  Tool access policies are rules that allow, ask or deny tools by name pattern, whatever way the tool was added. They exist at three scopes. The global scope, set here by an administrator, can allow, ask or deny. A custom agent and a single conversation thread can only add allow rules, so they widen access inside the global limits and can never weaken a global deny ([Tool access policies in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/tool-access-policies)). The `Allow` you set on `vm-recovery` is a custom-agent-level allow.

---

## 6d. Break things and watch

- [ ] 12. Power off a web VM

  Before you test, change one setting. The response plan `rp-web-vm-off` has the **Alert reinvestigation cooldown** on, with 3 hours. Within that window, a second firing of the same alert rule merges into the existing investigation thread instead of starting a new one ([Create an incident response plan in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/response-plan)). If you stop a VM a second time within three hours, to repeat the test or to try the other web VM, the new alert would join the first incident and the agent would do nothing. You want it to act every time, so turn the cooldown off for this lab.

  **12a. Turn the cooldown off for `rp-web-vm-off`**

  ![The plan edit view with Enable unticked under the alert reinvestigation cooldown (A) and the cooldown description (B)](images/42-sre-plan-cooldown-off.png)

  1. In the agent's left sidebar, select **Incidents**, then the tab **Triggers & response plans**.
  2. In the grid, select the plan name `rp-web-vm-off`. The **Edit incident response plan** dialog opens with the steps **Response plan** and **Incidents preview**.
  3. Scroll to **Alert reinvestigation cooldown** (B). Untick **Enable** (A). The **Cooldown time** box (`3` hours) turns grey and a warning group, **AAU consumption reminder**, appears: `Disabling this will start a new thread and investigation for every fire of this alert rule. For noisy rules this can drive significant token consumption. Only disable for critical alerts that require a fresh investigation every time.` ([Create an incident response plan in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/response-plan) gives the same warning.)
  4. Select **Next**, and on **Incidents preview** select **Save**. A toast reads `Incident response plan updated successfully`.
  5. Reload the page, open the plan again and check that **Enable** is still unticked.

  Verify that **Enable** is unticked after the reload. Change only `rp-web-vm-off`: `rp-sqlservice` keeps its cooldown.

  **12b. Stop the web VM**

  ![The Stop confirmation dialog for web001bmm1979z2 (A)](images/28-sre-stop-vm-dialog.png)

  1. Go to the Azure portal, `https://portal.azure.com`. In the search box at the top, type `Virtual machines`, then select **Virtual machines** under **Services**.
  2. Select `web${NNN}${suffix}z2`. The **Overview** shows **Status** `Running`.
  3. On the toolbar, select **Stop**. The dialog **Stop this virtual machine** asks `Do you want to stop 'web${NNN}${suffix}z2'?` and has the option **Apply force deallocate (Preview)**, unticked.
  4. Leave **Apply force deallocate (Preview)** unticked and select **Yes** (A). Note the time.

  The portal's **Stop** deallocates the VM. The **Status** goes from `Running` to `Deallocating` and then `Stopped (deallocated)`, which takes 1 to 2 minutes in most cases.

  Verify that **Status** reads `Stopped (deallocated)` after a minute or two. If it still reads `Running`, select **Refresh** on the toolbar: the portal doesn't always update on its own.

  When the deallocation completes, the activity log records `Microsoft.Compute/virtualMachines/deallocate/action` and the activity log alert from LAB05 fires, about five minutes after you confirmed the stop. The agent starts the VM about two minutes after the alert.

  **12c. See the alert in Azure Monitor**

  ![Monitor Alerts with the fired alert-web-vm-off-labuser001: the rule (A), Severity 4 - Verbose (B) and the fired time (C)](images/29-sre-alert-detail.png)

  1. In the Azure portal search box, type `Monitor` and select **Monitor** under **Services**. In the left menu, select **Alerts**.
  2. Set the time range to `Past 24 hours` if it isn't, and select **Refresh**.
  3. Select the alert `alert-web-vm-off-labuser${NNN}` (A). A detail pane opens.

  Verify that the alert fired with severity `4 - Verbose` (B) for `web${NNN}${suffix}z2` and that the fired time (C) is a few minutes after your stop. The detail pane says the event was `Microsoft.Compute/virtualMachines/deallocate/action`, `Initiated by` your lab user, with the monitor service `ActivityLog Administrative`. The **User response** reads `Acknowledged`: the agent acknowledged the alert within a minute of the fire, which it can do because its identity holds `Monitoring Contributor`. If the list shows only older alerts, or none, select **Refresh**. The alert needs about five minutes after the stop.

  **12d. Follow the agent's incident**

  ![The Incidents list: the alert row (A), the agent status (B) and the response plan rp-web-vm-off (C)](images/30-sre-incident-listed.png)

  1. Open the SRE agent site, `https://sre.azure.com`, select your agent and select **Incidents** in the left sidebar. Select **Refresh** if the list is empty or reads `No incidents found`.
  2. A row for the alert appears (A) with the severity `Sev4`, the alert status `Acknowledged`, the agent status `In progress` (B) and later `Completed`, and the response plan `rp-web-vm-off` (C). **Total alerts** counts the firings.

  Verify that a row for `alert-web-vm-off-labuser${NNN}` shows the response plan `rp-web-vm-off`. With the cooldown off, each alert starts its own investigation. The alert rule from LAB05 step 27 matches only `Succeeded` events, so one stop makes one alert and one incident.

  ![The incident thread: the plan matched (A) and the investigation started (B)](images/31-sre-thread-start.png)

  3. Select the alert title in the first row. The thread opens, headed `[Sev4] alert-web-vm-off-labuser${NNN}`.
  4. The thread starts with the card **New AzMonitor Alert Detected**, naming `Incident Platform: AzMonitor` and `Response plan: rp-web-vm-off` (A). Its **Incident description** reads `A web VM was powered off or deallocated` and **Monitored Resource** is `web${NNN}${suffix}z2`.
  5. Under it, `Alert received` and `Initiating investigation to assess the situation and identify potential causes` (B). Then the agent writes a plan, for example: check the runbook and the VM's state, start `web${NNN}${suffix}z2` only if it's off, then verify `nginx`, `eshop` and `/health`, and leave network, identity, access and sizing unchanged.

  Verify that the thread names the response plan `rp-web-vm-off` and the monitored resource `web${NNN}${suffix}z2` (A).

  ![The thread at its commands: the instance-view check that confirms the VM is running (A) and the guest check that failed (B)](images/32-sre-thread-commands.png)

  6. Scroll down and follow the steps. The agent reads the activity log through its tool, runs `az vm start -g LAB-${LabUserXXX} -n web${NNN}${suffix}z2`, then `az vm get-instance-view` (A) and `az monitor metrics list` to check the result. Each step is a card with a risk badge (`Low risk`, `Medium risk` or `Safe`) and a status mark. The agent started the VM **without asking for approval**, which is what `Allow` on `RunAzCliWriteCommands` and the plan's `Autonomous` mode mean together.
  7. Open the VM's activity log: in the Azure portal, open `web${NNN}${suffix}z2` and select **Activity log** in the left menu. Look at the `Start Virtual Machine` event. The caller is the agent's managed identity, not your lab user. The activity log can show the caller as the identity's object ID.

  Verify that the `Starting Azure resource` cards show `Low risk` with a green check (A) and that no approval prompt appears.

  The guest check, `az vm run-command invoke` to look at `nginx`, `eshop` and `/health` from inside the VM, was rejected before it ran (B), marked `Medium risk`, even though the write tool is `Allow`. The agent's own HTTP check of the public `/health` page returned `403`, which it read as the sandbox's outbound limits. So it fell back to the evidence it could get: the VM's power state, a fresh guest heartbeat and the load balancer's `Health Probe Status` for that VM's private address, back at 100 percent about two minutes after the start. It says so in its summary.

  ![The final summary of the thread (A) and the part about what stays unconfirmed (B)](images/33-sre-thread-summary.png)

  8. Scroll to the end of the thread and read the final summary (A, B).

  Verify that the summary names what fired, what was found and what was changed. For example, with the example values: `VM deallocated by LabUser001. Started only that VM. Verified: running, fresh guest heartbeat, load-balancer /health probe at 100%. Direct nginx/eshop and VM-local HTTP 200 remain blocked by guest-command access, so full application recovery is not confirmed.` The investigation record rates the impact `Partially recovered`: the VM is back, but the services inside it weren't verified directly.

  **12e. Read the investigation record**

  ![The investigation record timeline: the Timeline tab (A) and the entries: deallocation initiated, VM deallocated, alert fired, VM start succeeded and guest heartbeat observed (B)](images/34-sre-investigation-timeline.png)

  1. Go back to **Incidents** and select **View** in the **Investigation record** column of the incident row (it reads `View · v4`, for example). A panel opens, headed **Investigation record**.
  2. The three cards at the top are **Impact** (`Partially recovered`), **Root cause** (`Confirmed`) and **Next step**.
  3. Select **Timeline** (A). The list is in UTC, oldest first. It shows the deallocation by your lab user (B), the VM deallocated, the alert fired, the VM start and the guest heartbeat.
  4. Select **Gaps**. It lists what the agent couldn't establish, for example the guest run-command that was rejected.

  Verify that the timeline lists the events in order and that the first one names your lab user, `${LabUserXXX}@msftlabs.org`. The order is deallocation requested, VM deallocated, alert fired, VM start succeeded and guest heartbeat observed, about nine minutes from first to last.

  **12f. Confirm the recovery**

  ![The VM Overview showing Status Running (A)](images/35-sre-vm-running-again.png)

  1. In the Azure portal, open `web${NNN}${suffix}z2` > **Overview**. Select **Refresh** if the status looks stale.
  2. Open the load balancer in the browser, `http://<load-balancer-IP>/whoami`, using the public IP address of `lb-labuser${NNN}` from LAB04. Reload a few times.

  Verify that **Status** is `Running` (A), and that the load balancer in the browser answers from both VMs again.

  ![The Incidents list with every incident Completed (A) and the Completed counter (B)](images/36-sre-incident-completed.png)

  3. In the agent, open **Incidents** again.

  Verify that the incidents read `Completed` (A) and that the **Completed** counter in **Agent status** matches the number of rows (B).

  The alert stays `Acknowledged` and doesn't resolve on its own, because an activity log alert is stateless and its condition is always `Fired` ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)).

  > **Would you like to know more?** [Azure Monitor alerts in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/azure-monitor-alerts)

---

- [ ] 13. Stop the SQL Server service

  You stop the database service from inside the VM, the way a person or a crash would.

  **13a. Connect with Bastion and stop the service**

  ![The Run command blade of sql001bmm1979 with the banner that the list of commands is not available (A) and No Run Commands found (B)](images/39-sre-run-command-blocked.png)

  Your lab user can't use `sql${NNN}${suffix}` > **Operations** > **Run command**. The blade says `The list of commands is not available due to missing permissions or location-specific limitations` (A) and `No Run Commands found.` (B). So you connect over RDP with Bastion, as in LAB03 step 15.

  1. In the Azure portal search box, type `Virtual machines` and select **Virtual machines** under **Services**. Select `sql${NNN}${suffix}`.
  2. Select **Connect** > **Bastion**. Set **Authentication Type** to `VM Password`, **Username** to `labAdmin` and **VM Password** to the password you set for this VM in LAB03.
  3. Select **Connect**. A new browser tab opens with the VM desktop and Server Manager.
  4. On the VM, open **PowerShell** as administrator, as you did in LAB03 step 15. Run:

     ```powershell
     Stop-Service MSSQLSERVER -Force
     ```

  5. Run this check straight away. It prints both services:

     ```powershell
     Get-Service MSSQLSERVER,SQLSERVERAGENT | Format-Table Name,Status
     ```

  Verify that the check lists `MSSQLSERVER` and `SQLSERVERAGENT` with the status `Stopped`.

  `Stop-Service` sends a stop message to the Windows service controller. `-Force` is required to stop a service that has dependent services, and SQL Server Agent depends on the SQL Server service, so both stop ([Stop-Service](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/stop-service?view=powershell-7.6)).

  The Windows System log writes event 7036 for the SQL Server service, and the Windows rule from LAB05 sends it to the workspace. The alert rule `alert-sqlservice-labuser${NNN}` runs its query every minute, so the alert fires about a minute and a half after the stop.

  **13b. See the alert**

  ![The alert detail of alert-sqlservice-labuser001: the rule (A), Severity 1 - Error (B), the condition (C) and why it resolved (D)](images/52-sre-sql-alert-detail.png)

  1. In the Azure portal, open **Monitor** > **Alerts**, select **Refresh** and select `alert-sqlservice-labuser${NNN}` (A). It's a log search alert, and its affected resource is your workspace, `law-labuser${NNN}-${suffix}`, not the VM.

  Verify that `alert-sqlservice-labuser${NNN}` fired with severity `1 - Error` (B). Its **User response** reads `Acknowledged` as the agent picks it up. Once the service runs again the alert condition shows `Resolved` (C), and **Why did this alert fire?** says the query condition didn't cross the threshold (D). **Value (when alert fired)** is 1 against a threshold of 0.

  Unlike the activity log alert in step 12, a log search alert resolves by itself. For a rule that runs every minute, that happens after 10 minutes without a match ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)).

  **13c. Follow the incident**

  ![The Incidents list: the new Sev1 row (A), the severity (B), In progress (C) and the response plan rp-sqlservice (D)](images/53-sre-sql-incident-listed.png)

  1. In the SRE agent, select **Incidents**, then **Refresh**.

  Verify that a new row `alert-sqlservice-labuser${NNN}` appears (A) with the severity `Sev1` (B), the agent status `In progress` (C) and the response plan `rp-sqlservice` (D).

  ![The thread start: the plan matched (A), the alert received (B) and the agent's plan (C)](images/54-sre-sql-thread-start.png)

  2. Select the alert title. The thread opens with the card **New AzMonitor Alert Detected** (A): `Sev1`, `Incident Platform: AzMonitor` and `Response plan: rp-sqlservice`, the description `The SQL Server service on sql${NNN}${suffix} stopped` and the monitored resource, your workspace. Then `Alert received` and `Initiating investigation` (B), and the agent's plan (C): follow the recovery runbook, confirm the SQL services' current state, start only stopped services, then verify SQL and a web VM's `/health` response.

  ![The Memory Search results citing knowledge_vm-recovery-runbook.md.md (A and B), and the agent's text (C)](images/55-sre-sql-memory-search.png)

  3. Scroll down. This time the agent searches its memory for the runbook: **View Memory Search Results** cards show `1 relevant items found • 1 documents` and the source `knowledge_vm-recovery-runbook.md.md` (A, B). That's `SearchMemory` from step 9 at work. The agent's text (C) says it will check the VM power state and both service states, start only stopped services in dependency order, then recheck them.

  Verify that the thread cites `knowledge_vm-recovery-runbook.md.md` as a source.

  ![The thread's command cards for the SQL VM: the power-state check (A), the run-command on the SQL VM (B) and the service commands (C)](images/56-sre-sql-commands.png)

  4. Keep scrolling and follow the commands. The agent's commands can differ from run to run. A typical run, in order, is that the agent:

     1. read the power state of a web VM with `az vm get-instance-view`;
     2. ran `az vm run-command invoke` on `sql${NNN}${suffix}` with `Get-Service` and got `MSSQLSERVER` and `SQLSERVERAGENT` both `Stopped`;
     3. tried a script with `$ErrorActionPreference='Stop'` and an `if` around `Start-Service`, which failed with `Error: HTTP method override headers are not allowed.`;
     4. ran `Start-Service MSSQLSERVER; Start-Service SQLSERVERAGENT; Get-Service ...`, which completed with both `Running`;
     5. re-checked with a separate `Get-Service`, both `Running`;
     6. checked the web VMs: `systemctl is-active nginx eshop` returned `active active`, and a `wget --spider` of `http://localhost/health` returned `HTTP/1.1 200 OK`.

  Guest commands that contain `curl` are rejected before they return output, with `ValidationError` and an empty result. That's why the runbook uses `wget --spider` and not `curl`. The same rejection likely explains the guest check that failed in step 12, which also ran a health request from a script.

  The agent asked for no approval because `RunAzCliWriteCommands` is `Allow` on `vm-recovery`, the plan is `Autonomous`, and the agent's identity holds `Virtual Machine Contributor`. The `Error: HTTP method override headers are not allowed.` on a command card isn't a failure of the recovery: the agent retried the plain `Start-Service` version and it worked.

  ![The final summary: both services started and verified (A)](images/58-sre-sql-summary.png)

  5. Scroll to the end and read the final summary (A). It says the agent started the two services in order, independently confirmed both `Running`, and saw the local `/health` page return 200. It also notes that no update could be posted to the Azure Monitor incident. The source `knowledge_vm-recovery-runbook.md.md` is listed above it.

  ![The investigation record timeline: the Get-Service check showing both services stopped and the Start-Service step (A, B)](images/59-sre-sql-record.png)

  6. Select **View** in the **Investigation record** column of the incident row and open the **Timeline** tab. After `Get-Service` showed both services stopped (A), the agent ran `Start-Service MSSQLSERVER` followed by `SQLSERVERAGENT` (B). The record rates the impact `Recovered` and the root cause `Unknown`. The agent restored the service but found no fault in the logs to explain the stop, because you stopped it by hand.

  ![The Incidents list with the SQL incident Completed (A)](images/60-sre-sql-incident-completed.png)

  7. Go back to **Incidents**.

  Verify that the incident reads `Completed` (A) and that the store lists products again at `http://<load-balancer-IP>/`, using the public IP address of `lb-labuser${NNN}` from LAB04. In the Bastion session, `Get-Service MSSQLSERVER,SQLSERVERAGENT | Format-Table Name,Status` shows both `Running`.

  > **Would you like to know more?** [Execute mitigations in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/execute-mitigations)

---

- [ ] 14. Walk through the rest of the agent

  This step only looks at the other pages, and you change nothing. Pages under **Build + configure** open from the second sidebar: in the agent's left sidebar select **Build + configure**, then pick the page under **Context**, **Extensions** or **Monitor**.

  **14a. Automation**

  ![The Automation page with the title (A), the toolbar (B), the filters Scheduled tasks and HTTP triggers (C) and Create (D)](images/43-sre-automation.png)

  1. In the agent's left sidebar, select **Automation**.
  2. The page reads `Set the agent to run checks on a schedule or respond automatically to alerts, webhooks, and connector events.` Only **Create** and **Refresh** are enabled, and the filters show **Scheduled tasks (0)** and **HTTP triggers (0)**.

  Verify that the page (A) is empty, with the message `Create automations based on a schedule or event` and a **Create** button (D).

  The **Automation** page holds scheduled tasks, which run on a schedule you define (health checks, cleanup, compliance sweeps), and HTTP triggers, which start the agent from an outside event. A task has a run mode, Review or Autonomous, in the same way a response plan does ([Run modes in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/run-modes)).

  **14b. Connectors**

  ![The Connectors page with the title (A), the toolbar (B) and the connector law-labuser001, Log Analytics, Connected (C)](images/44-sre-connectors.png)

  1. Select **Build + configure**, then under **Extensions** select **Connectors**.
  2. The page reads `Add a connector to give the agent additional tools for automating incident handling.`

  Verify that the group **Telemetry** holds one row, `law-labuser${NNN}`, with the service `Log Analytics`, the status `Connected` and the source `Agent` (C).

  The **Connectors** page lists the data sources you added, here the workspace from step 5. Azure Resource Manager and the Azure CLI are already built in through the agent's managed identity and RBAC. The Azure Monitor alerts reach the agent through the incident platform from step 7, which is a separate setting from connectors ([Connectors in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/connectors)).

  **14c. Skills**

  ![The Skills page with the title (A), the tabs (B), 37 of 45 skills active (C) and the Turn on and Turn off buttons (D)](images/45-sre-skills.png)

  1. Under **Extensions**, select **Skills**.
  2. The page reads `Skills are specialized knowledge and capabilities available to your agent.` The first three skills, `executing_code_in_workspace`, `memory_search` and `self_manual`, are locked on.

  Verify that the counter reads `37/45 active skills` (C).

  A skill is a procedure: a `SKILL.md` file with optional tools attached. The agent decides which skill to load from its description and your question, and both the default agent and custom agents can use them. The 37 active skills are why the custom agent form in step 9 said it inherits 37 global skills ([Skills in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/skills)).

  **14d. Hooks**

  ![The Hooks page with the title (A), Create hook (B), the search box (C) and no hooks yet (D)](images/46-sre-hooks.png)

  1. Under **Extensions**, select **Hooks**.
  2. The page reads `Hooks are user-defined shell commands or LLM prompts that can be used to add checks or custom logic at specific points in the agent's execution.`

  Verify that the page reads `No hooks found` with `Create your first hook to add safety and governance controls.` (D).

  A hook runs at a defined point in the agent's lifecycle, such as after a tool runs or when the agent stops. You can use one to enforce a policy or to call an approval workflow ([Overview of Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/overview)).

  **14e. Custom instructions**

  ![The Custom instructions page with the title (A), the Instructions text area (B), the 0/16384 bytes counter (C) and Save changes and Undo changes (D)](images/47-sre-custom-instructions.png)

  1. Under **Extensions**, select **Custom instructions**.
  2. The page reads `Add always-on guidance for the default agent behavior.`

  Verify that the text area is empty and the counter reads `0/16384 bytes` (C).

  The text area takes always-on instructions for the default agent, up to 16,384 bytes. The instructions you gave `vm-recovery` in step 9 apply to that custom agent only.

  **14f. Session insights**

  ![Session insights listing two insights, with the title (A), the insight list (B), Refresh (C), Go to Thread (D) and the timeline (E)](images/48-sre-session-insights.png)

  1. Select **Build + configure**, then under **Monitor** select **Session insights**.
  2. The page reads `Review insights generated from agent session activity.` Select an insight in the list: **TIMELINE** (E) shows a status for each entry (`Initial`, `Success`, `Resolved`) and **EVALUATION** has **What Went Well** and **What Didn't Go Well**. **Go to Thread** (D) opens the thread.

  Verify that an insight for your runbook question is listed, titled like `VM Recovery Runbook SQL Server Service Guidance Lookup`.

  A session insight is the agent's evaluation of one thread. Thirty minutes after a thread goes quiet, the agent evaluates it and indexes what it learned: symptoms, the steps that worked, the root cause and pitfalls ([Memory and knowledge in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/memory)).

  **14g. Agent consumption**

  ![Agent consumption with the title (A), the monthly AAU limit (B), Change AAU allocation (C) and this month's active flow by Chats, Incidents, Scheduled tasks and Triggers (D)](images/49-sre-agent-consumption.png)

  1. Under **Monitor**, select **Agent consumption**.
  2. The page reads `Azure SRE Agent billing is measured in Azure agent units (AAU).` The line **Monthly AAU limit** (B) reads `Always-on flow + 10,000 active flow AAUs`, with a **Change AAU allocation** button (C). **Total active flow consumption** (D) shows the total against `10,000` and the split into **Chats**, **Incidents**, **Scheduled tasks** and **Triggers**.

  Verify that the panel (D) shows a total and the four counters.

  The page shows this month's use against the limit. The number grows when you leave the reinvestigation cooldown off, because every alert then starts its own investigation.

  **14h. Live reports**

  ![The Live reports page, in preview, with the title and Preview tag (A), New report (B), the empty state (C) and the sidebar item (D)](images/50-sre-live-reports.png)

  1. In the agent's left sidebar, select **Live reports** (D).
  2. The page reads `Custom dashboards authored by chatting with the agent. Open one to see fresh data each time.` It has a **New report** button (B).

  Verify that the page reads `No live reports yet` (C).

  **14i. Operations hub**

  ![The Operations hub with the Overview, Incident Analytics and Automation tabs (A), Pending Actions (B), System Health (C) and the Daily Volume by Source chart (D)](images/37-sre-operations-hub.png)

  1. In the agent's left sidebar, select **Operations hub**.
  2. The page reads `View key metrics, insights, and incident analytics for your agent at a glance.` Under the tabs (A), a strip reads `Code is not configured`: **Code** is open, and **Logs**, **Incidents**, **Azure resources** and **Knowledge files** are ticked.
  3. Read **Pending Actions** (B), which queues anything waiting on approval, and **System Health** (C).

  Verify that **Pending Actions** reads `No pending actions` and **System Health** shows `Live`, **Agent Process** `Healthy`, **Connectors Overview** `1 Healthy` and the active connector `law-labuser${NNN}` as `Connected`.

  **14j. Settings**

  ![The Settings General page with Agent permissions level Reader (A) and Agent mode Review (B)](images/38-sre-settings.png)

  1. In the agent's left sidebar, select **Settings**.
  2. Under **Agent settings**, **Agent permissions level** (A) reads `Reader` and **Agent mode** (B) reads `Review`.
  3. Scroll to **Azure settings**: **Name** `sre-labuser${NNN}` and **Resource group** `LAB-${LabUserXXX}`. **Stop** temporarily stops the agent from all activities, and the always-on agent unit consumption continues. The **Workspace configuration** tab holds networking: which hosts, package registries and code repositories the agent can reach.

  Verify that **Name** reads `sre-labuser${NNN}` and that **Agent mode** reads `Review`.

  Settings still shows **Agent mode** `Review` and **Agent permissions level** `Reader`, although you chose `Privileged` in step 6 and set both plans to `Autonomous`. The agent-level mode is only the fallback for a response plan or scheduled task that has no mode of its own, so the plan's `Autonomous` is what applied ([Run modes in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/run-modes)). What the agent can do is limited by the roles on its managed identity ([Execute mitigations in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/execute-mitigations)).

  The four built-in roles for working with the agent are **SRE Agent Reader**, **Standard User**, **Author** and **Administrator**. You hold Administrator because you created the agent. Azure Owner and Contributor don't replace them, because they grant control-plane actions and not SRE Agent data actions ([User roles and permissions in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/user-roles)).

  Beyond the Azure Monitor connection you made, the agent connects to code repositories on GitHub and Azure DevOps, PagerDuty and ServiceNow, Teams and Outlook, and external MCP servers ([Overview of Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/overview)).

  > **Would you like to know more?** [Overview of Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/overview)

---

## Check your work

Your resource group now also holds the agent `sre-labuser${NNN}`, its user-assigned managed identity `sre-labuser${NNN}-<random>`, an Application Insights resource, a Log Analytics workspace whose name starts with `workspace`, and a smart detection alert rule that Application Insights uses to warn of failure anomalies, named `Failure Anomalies - ` followed by the Application Insights name. All three VMs are running.

[Lab guides](../LabGuides.md) | [Previous: LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts](../LAB05/lab05.md)

<!--
PROMPT (owner, kept verbatim):

> PROMPT: 6. Lab06: Azure SRE Agent
>    - Deploy Azure SRE Agent
>    - Auto remedieate SqlService Not Running and VM Powered Off
>    - Setup End to End and Explain each of the features and abilities.
-->
