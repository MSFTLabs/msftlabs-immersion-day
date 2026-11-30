# LAB05 - Observability: Resource Graph, telemetry, data collection, dashboards and alerts

[Lab guides](../LabGuides.md) | [Previous: LAB04 - Web tier: load balancer and two Ubuntu VMs](../LAB04/lab04.md) | [Next: LAB06 - Azure SRE Agent: investigate and recover](../LAB06/lab06.md)

You query your resource group with Azure Resource Graph, find where each kind of telemetry lands, build data collection rules for the Windows and Linux VMs, turn on Change Tracking, draw a Grafana dashboard from the workspace, and create the alerts that LAB06's agent responds to. LAB06 uses the action group and alert rules from this lab.

## Before you start

- [ ] Signed in to `https://portal.azure.com` as your lab user, `${LabUserXXX}@msftlabs.org`.
- [ ] LAB01 to LAB04 are complete, and `sql${NNN}${suffix}`, `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` are running.
- [ ] `law-labuser${NNN}-${suffix}` is your Log Analytics workspace, and VM Insights is enabled on all three VMs (LAB03 step 19 and LAB04 step 16).
- [ ] You know your lab user name, lab user number and suffix from LAB02 (see the table below).
- [ ] PowerShell 7 and the Azure CLI are available on your lab desktop. Step 26 uses them.

Replace these placeholders with your own values wherever they appear in steps, queries and commands.

| Placeholder     | Meaning                                      | Example value |
| --------------- | -------------------------------------------- | ------------- |
| `${LabUserXXX}` | your lab user name, with the capital letters | `LabUser001`  |
| `${NNN}`        | the three-digit number of your lab user      | `001`         |
| `${suffix}`     | your initials plus birth year, lower case    | `bmm1979`     |

---

## 5a. Query your resources with Resource Graph

- [ ] 1. Open Resource Graph Explorer

  ![Resource Graph Explorer with an empty query tab: the Run button is greyed out (A), the editor is empty (B), the schema browser sits on the left (C) and the Get started pane lists starter queries (D)](images/01-arg-explorer-empty.png)

  1. In the search box at the top of the portal, type `Resource Graph Explorer`, then select **Resource Graph Explorer** under **Services**.
  2. The explorer opens with one query tab, **New query 1**. **Run** (A) stays greyed out until the editor (B) has text.
  3. Next to `Directory (MSFTLABS)` above the schema browser (C), select **Select scope**.
  4. Leave **Type** and **Allow partial scopes** as they are, and select **Cancel**.

  Verify that the explorer is back on the empty query tab and that the scope still reads `Directory`.

  Azure Resource Graph is a service that lets you query the properties of your Azure resources, such as name, type, location, VM size and power state, with one search instead of opening each resource's page. Azure Resource Manager on its own can only filter on name, ID, type, resource group, subscription and location, and getting anything more detailed means asking each resource provider about one resource at a time. Resource Graph hands you those provider properties in a single query ([What is Azure Resource Graph?](https://learn.microsoft.com/en-us/azure/governance/resource-graph/overview)).

  The **Select scope** button sets which directory, management group or subscription a query covers ([Quickstart: Run Resource Graph query using Azure portal](https://learn.microsoft.com/en-us/azure/governance/resource-graph/first-query-portal)). It stays on `Directory`, and Resource Graph only returns resources you have at least read access to. Each query also filters on your resource group with `where resourceGroup =~ 'LAB-${LabUserXXX}'`, so the results hold only your own resources.

  Resource Graph keeps its own copy of the data. When a resource changes, Azure Resource Manager notifies Resource Graph and it updates its database, so the data arrives with a short delay and isn't strongly consistent ([What is Azure Resource Graph?](https://learn.microsoft.com/en-us/azure/governance/resource-graph/overview)). A VM you stopped a second ago can still show as running.

---

- [ ] 2. Count your resources by type

  ![Resource Graph Explorer after running the count query: Run (A), the query text (B), the Results tab (C) and the grid with the columns type and count_ (D)](images/03-arg-q1-results.png)

  1. Select the **+** next to the **New query 1** tab to open a new query tab.
  2. Paste this query into the empty editor (B) and replace `${LabUserXXX}` in the second line (`where resourceGroup =~ 'LAB-${LabUserXXX}'`) with your lab user name:

  ```kql
  Resources
  | where resourceGroup =~ 'LAB-${LabUserXXX}'
  | summarize count() by type
  | order by count_ desc
  ```

  3. Select **Run** (A).

  Verify that the **Results** tab (C) lists one row per resource type with its count, about 17 rows (D). `microsoft.compute/virtualmachines/extensions` is at the top with 8: the Azure Monitor agent, the Defender extensions and the SQL extension.

  If you see `InvalidQuery` after you paste: the editor still held earlier text and the new query was appended to it. Open a new query tab with **+** and paste into the empty editor.

  ![The Charts tab (A) with the chart type Pie chart (B) and a pie of count_ by type (C)](images/04-arg-q1-chart.png)

  4. Open the **Charts** tab (A).
  5. Open the chart type list (B), which defaults to **Bar chart**, and select **Pie chart**.

  Verify that the page shows a pie titled `count_ by type` with one slice per resource type (C).

  Resource Graph's query language is based on the Kusto Query Language (KQL), which you use again on the Log Analytics workspace in 5b ([Understanding the Azure Resource Graph query language](https://learn.microsoft.com/en-us/azure/governance/resource-graph/concepts/query-language)). A query starts with a table name, here `Resources`, and each `|` passes the rows on to the next operator. `where` keeps the rows that match, and `=~` compares text without regard to case. `summarize count() by type` groups the rows by type and counts each group in a column called `count_`, and `order by count_ desc` puts the biggest count first.

  The operators run in the order you write them. Putting `limit` before `order by` takes some rows and then sorts them, and the reverse sorts everything and then takes the top rows ([Quickstart: Run Resource Graph query using Azure portal](https://learn.microsoft.com/en-us/azure/governance/resource-graph/first-query-portal)). The same page says a chart needs a query that returns counts, as this one does. A query that returns a list can't be charted.

---

- [ ] 3. List the VMs with size, OS and power state

  ![The VM inventory results: the three VM names (A) and the power column reading PowerState/running (B)](images/05-arg-q2-results.png)

  1. Select **+** to open a new query tab.
  2. Paste the query into the empty editor and replace `${LabUserXXX}` in the third line with your lab user name:

  ```kql
  Resources
  | where type =~ 'microsoft.compute/virtualmachines'
  | where resourceGroup =~ 'LAB-${LabUserXXX}'
  | project name, location, zones, vmSize = properties.hardwareProfile.vmSize, os = properties.storageProfile.osDisk.osType, power = properties.extended.instanceView.powerState.code
  | order by name asc
  ```

  3. Select **Run**.

  Verify that you get three rows (A): `sql${NNN}${suffix}` (Windows), `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` (Linux), all `Standard_D2s_v5`, all `PowerState/running` (B). The zones column shows `["1"]` and `["2"]`.

  `project` picks the columns to show, and `vmSize = properties.hardwareProfile.vmSize` gives a column a name of your own. The dots walk down into the `properties` JSON of each VM. The power state isn't one of the basic Resource Manager properties. Resource Graph returns it as an extended property, `properties.extended.instanceView.powerState.code`, which is available for some resource types as a preview feature ([Understanding the Azure Resource Graph query language](https://learn.microsoft.com/en-us/azure/governance/resource-graph/concepts/query-language)).

---

- [ ] 4. List the extensions and the data collection rules

  ![The extensions query results: sql001bmm1979 with the Windows agent (A), web001bmm1979z1 (B) and web001bmm1979z2 (C) with AzureMonitorLinuxAgent](images/06-arg-q3-results.png)

  1. Select **+** to open a new query tab.
  2. Paste this query into the empty editor and replace `${LabUserXXX}` in the third line with your lab user name:

  ```kql
  Resources
  | where type =~ 'microsoft.compute/virtualmachines/extensions'
  | where resourceGroup =~ 'LAB-${LabUserXXX}'
  | project vm = tostring(split(id, '/')[8]), extension = name, publisher = tostring(properties.publisher), version = tostring(properties.typeHandlerVersion)
  | order by vm asc
  ```

  3. Select **Run**.

  Verify that every VM has an Azure Monitor agent row (A, B, C): `AzureMonitorWindowsAgent` on `sql${NNN}${suffix}` and `AzureMonitorLinuxAgent` on the two web VMs, publisher `Microsoft.Azure.Monitor`.

  The Azure Monitor Agent (AMA) runs inside a VM and collects data from the guest operating system. Without it, Azure Monitor sees only the host that runs the VM ([Azure Monitor Agent overview](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-overview)). It installs as a VM extension, so it shows up here. An extension's ID ends `.../virtualMachines/<vm name>/extensions/<extension name>`, which makes `split(id, '/')[8]` the VM name. That's position 8 counting from 0, because position 0 is empty: the ID starts with a slash. `tostring()` turns a value from `properties` into plain text.

  ![The data collection rule query results: the three msvmi rules (A, B, C), all in centralus](images/07-arg-q4-results.png)

  4. Select **+** again to open another new query tab, because a query pasted over leftover text fails.
  5. Paste this query and replace `${LabUserXXX}` in the third line with your lab user name:

  ```kql
  Resources
  | where type =~ 'microsoft.insights/datacollectionrules'
  | where resourceGroup =~ 'LAB-${LabUserXXX}'
  | project name, kind, location
  ```

  6. Select **Run**.

  Verify that the three `msvmi-centralus-...` rules are listed (A, B, C), all in `centralus`, with an empty `kind` column. VM Insights created them in LAB03 and LAB04, one for each VM. A data collection rule is the Azure resource that tells the agent what to collect and where to send it ([Data collection rules (DCRs) in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/data-collection-rule-overview)). Step 12 opens one. If the portal shows a **Draft with Copilot** box over the editor, ignore it.

---

- [ ] 5. Find a resource type with the schema browser

  ![The schema browser filtered to microsoft.compute/virtualmachines (A) with the resources table expanded (B) and the editor lines added by clicking a type (C)](images/08-arg-schema-browser.png)

  1. Select **+** to open a new query tab.
  2. In the schema browser on the left, open the **Tables** tab.
  3. In the search box, type `microsoft.compute/virtualmachines` (A). The list filters to the tables that hold that type.
  4. Expand the `resources` table (B) by selecting its name. Its child rows are resource types.
  5. Select the type `microsoft.compute/virtualmachines` (B).

  Verify that the editor received two lines (C): the table name, and a `where type =~` filter for the type you clicked. Selecting a property under a type adds a `where` line for it with a placeholder value.

  To write a query you need the exact resource type name and the property names under it, such as `microsoft.compute/virtualmachines` and `properties.hardwareProfile.vmSize`. The schema browser lists every resource type that Resource Graph supports and that exists in your tenant, and clicking a type or property writes the filter line for you ([Quickstart: Run Resource Graph query using Azure portal](https://learn.microsoft.com/en-us/azure/governance/resource-graph/first-query-portal)).

---

- [ ] 6. Save the inventory query

  ![The Save query pane with the name LAB05 VM inventory (A), the description (B), Type Private queries (C) and Save (D)](images/09-arg-save-pane.png)

  1. Go back to the query tab where you ran the VM inventory query in step 3. If the tab no longer holds the query, paste the query from step 3 again and select **Run**.
  2. In the toolbar, select **Save**. The **Save query** pane opens.
  3. Type `LAB05 VM inventory` in **Name** (A) and `Lab VMs with size, OS and power state` in **Description** (B). Leave **Type** (C) on `Private queries`.
  4. Select **Save** (D). The tab title changes to the name you gave the query.
  5. Select **Queries** at the top right of the explorer to open the **Open a query** pane.

  Verify that the pane lists `LAB05 VM inventory` under **Query Name**.

  A private query is saved in your own portal settings, so only you can see it, and it isn't a Resource Manager resource. A shared query is a Resource Manager resource saved in a resource group, so Azure RBAC controls who can use it ([Tutorial: Create and share an Azure Resource Graph query in the Azure portal](https://learn.microsoft.com/en-us/azure/governance/resource-graph/tutorials/create-share-query)). The lab uses a private query because nobody else needs it.

---

## 5b. Find your telemetry

Azure Monitor keeps telemetry in three stores. Metrics are numbers sampled over time and go to the metrics database. Logs are records, and they go to a Log Analytics workspace, a store made of tables that you query with KQL. The activity log, which records management operations on your resources, is a separate store with its own page in the portal ([Monitor Azure Virtual Machines](https://learn.microsoft.com/en-us/azure/virtual-machines/monitor-vm)).

- [ ] 7. Start with what the platform gives you for free

  ![The VM left menu expanded to Monitoring: Insights (now Monitor) (B), Alerts (C), Metrics (D), Diagnostic settings (E) and Logs (F)](images/11-vm-monitoring-menu.png)

  1. In the search box at the top of the portal, type `Virtual machines`, then select **Virtual machines** under **Services**.
  2. Select `web${NNN}${suffix}z1`.
  3. In the left menu, scroll down to the **Monitoring** group (A). Change tracking and Inventory are in the **Operations** group above it.
  4. Select **Metrics** (D).
  5. Open the **Metric Namespace** list and select `Virtual Machine Host`, the only standard entry on this VM. These are host metrics, and nothing was set up to get them.

  ![The Percentage CPU chart of web001bmm1979z1 for the last hour: the metric (A), the line (B) and the time range (C)](images/13-vm-metrics-cpu.png)

  6. Open the **Metric** list and select `Percentage CPU`.
  7. Leave **Aggregation** on `Avg`, which averages the samples in each time slice. The metric appears as a pill (A) in the chart header.
  8. Select the time button at the top right (C), which reads `Local Time: Last 24 hours (Automatic)`, and select **Last hour**.

  Verify that the chart shows a line (B). The VM is nearly idle, so expect a value around 1 percent.

  Azure Monitor collects host data without any setup: host performance metrics, the activity log and boot diagnostics. Data from inside the VM, about the operating system and the applications, needs the Azure Monitor Agent and a data collection rule ([Monitor Azure Virtual Machines](https://learn.microsoft.com/en-us/azure/virtual-machines/monitor-vm)). That's why `Percentage CPU` already has a line and free disk space doesn't.

---

- [ ] 8. Query the workspace

  ![The workspace Logs blade in Simple mode with the Tables list grouped by category (A) and the Virtual Machines category (B)](images/14-law-logs-tables.png)

  1. In the search box at the top of the portal, type `Log Analytics workspaces`, then select **Log Analytics workspaces** under **Services**.
  2. Select `law-labuser${NNN}-${suffix}`, then select **Logs** in the left menu.
  3. If a **Queries hub** dialog opens, close it with its **X** button.
  4. In the left pane, find **Virtual Machines** (B) under **Tables** (A). A table doesn't exist in the workspace until the first records for it arrive ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings)).
  5. The editor opens in **Simple mode**. Open the mode list at the right end of the query bar and select **KQL mode**.

  Verify that the mode list reads `KQL mode`.

  For each query below, select all the text in the editor, paste the query and select **Run** (A in the images).

  ![The Usage query results: DataType and MB per table, InsightsMetrics at the top (C)](images/15-law-usage-query.png)

  ```kql
  Usage
  | where TimeGenerated > ago(24h)
  | summarize MB = round(sum(Quantity), 1) by DataType
  | order by MB desc
  ```

  `Usage` is a table the workspace keeps about itself. Each row says how much data of one `DataType`, which is a table name, arrived in an hour, and `Quantity` is that size in MB ([Usage](https://learn.microsoft.com/en-us/azure/azure-monitor/reference/tables/usage)). Every table also has a `TimeGenerated` column, and `ago(24h)` means 24 hours before now, so the `where` line keeps the last day. The result is what you ingested in that day, per table (C). Expect `InsightsMetrics` first, then `AzureDiagnostics`, `AzureMetrics`, `Heartbeat` and `StorageBlobLogs`.

  ![The Heartbeat query results: the three computers web001bmm1979z1, web001bmm1979z2 and sql001bmm1979 (C)](images/16-law-heartbeat-query.png)

  ```kql
  Heartbeat
  | where TimeGenerated > ago(1h)
  | summarize LastSeen = max(TimeGenerated) by Computer, OSType, ComputerEnvironment
  ```

  Verify that all three VMs appear (C), two `Linux` and one `Windows`, `ComputerEnvironment` `Azure`. An agent that communicates properly with Azure Monitor sends a record to `Heartbeat` every minute ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)). When data goes missing, check here first: a VM that isn't listed has either stopped or lost contact with Azure Monitor.

  ![The InsightsMetrics CPU query results: AvgCpu per computer (C)](images/17-law-cpu-query.png)

  ```kql
  InsightsMetrics
  | where TimeGenerated > ago(15m)
  | where Namespace == 'Processor' and Name == 'UtilizationPercentage'
  | summarize AvgCpu = round(avg(Val), 1) by Computer
  ```

  This is the guest CPU the VM Insights data collection rule collects, one row per VM (C). `InsightsMetrics` also holds `LogicalDisk` and `Memory` counters, which you use for the disk alert in 5g.

  ![The AzureDiagnostics query results: NETWORKSECURITYGROUPS events per category (C)](images/18-law-azurediag-query.png)

  ```kql
  AzureDiagnostics
  | where TimeGenerated > ago(24h)
  | summarize Events = count() by ResourceType, Category
  | order by Events desc
  ```

  This table holds resource logs, the records a resource writes about its own operation, from the diagnostic settings of LAB01 and LAB02. Here they come from the network security groups (C). Azure resources write to the workspace through diagnostic settings, and VMs write to it through an agent and a data collection rule.

  ![The Logs toolbar with the three-dot menu open: Run (A), Time range (B), Save (C), Share (D) and New alert rule (E)](images/19-law-logs-toolbar.png)

  The **...** menu has **New alert rule** (E). It creates a log alert rule, which is a saved query that Azure Monitor runs on a schedule. You use it in 5g.

---

- [ ] 9. Read the activity log

  ![The Monitor activity log with the filter row (A) and an event row, Create or update data collection rule, Succeeded (B)](images/20-activity-log.png)

  1. In the search box at the top of the portal, type `Activity log`, then select **Activity log** under **Services**. The page opens as **Monitor | Activity log**.
  2. Leave the filter row (A) on its defaults, which include `Timespan : Last 6 hours`. The list covers the whole subscription, so it holds more than your resource group.
  3. Find a row whose **Operation name** is `Create or update data collection rule` and whose **Status** is `Succeeded` (B). Each row is a control-plane operation: who did what to which resource, and whether it worked. The **Event initiated by** column names the caller.
  4. Select that row to open the side pane.
  5. On the **Summary** tab, read the **Operation name**, the status, the time and **Event initiated by**.
  6. Select the **JSON** tab. It holds everything the platform recorded, including the caller's IP address and claims.
  7. Close the side pane without changing anything.

  Verify that the **Summary** tab names `${LabUserXXX}@msftlabs.org` as the caller of the data collection rule operations you made in LAB03 and LAB04.

  The activity log records management operations on your resources, such as creating a VM, which Azure also calls control-plane operations ([Activity log in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/essentials/activity-log)). When something stopped a VM, this is where you find out who did it. You build an alert on exactly this data in 5g.

---

- [ ] 10. See where the diagnostic settings go

  ![The diagnostic setting send-to-law of lb-labuser001: the name (A), allLogs (B), AllMetrics (C), Send to Log Analytics workspace (D) and the workspace (E)](images/22-lb-diag-setting.png)

  1. In the search box at the top of the portal, type `Load balancers`, then select **Load balancers** under **Services**.
  2. Select `lb-labuser${NNN}`.
  3. In the left menu, under **Monitoring**, select **Diagnostic settings**. The table lists one setting, `send-to-law`, with your workspace in the **Log Analytics workspace** column.
  4. Open `send-to-law` with its **Edit setting** link.
  5. Check that **Diagnostic setting name** (A) is `send-to-law`, that `allLogs` (B) and `AllMetrics` (C) are ticked, and that **Send to Log Analytics workspace** (D) is ticked with `law-labuser${NNN}-${suffix}` (E) selected. Nothing else is ticked.
  6. Close the setting with the **X** at the top right, without changing anything.

  Verify that the list still has `send-to-law`, the setting you made in LAB04.

  A diagnostic setting selects log categories and metrics from one resource and sends them to a destination, here your workspace. `allLogs` is a category group that covers every log category the resource has, and `AllMetrics` sends its platform metrics ([Diagnostic settings in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/diagnostic-settings)).

---

## 5c. The Azure Monitor Agent and the rules that drive it

- [ ] 11. Find the agent on your VMs

  ![The Extensions + applications page of web001bmm1979z1 with the AzureMonitorLinuxAgent row, version 1.45.1, Provisioning succeeded (A)](images/27-vm-extensions.png)

  1. In the search box at the top of the portal, type `Virtual machines`, then select **Virtual machines** under **Services**, and select `web${NNN}${suffix}z1`.
  2. In the left menu, under **Settings**, select **Extensions + applications**.
  3. Find the row `AzureMonitorLinuxAgent` (A). The Azure Monitor Agent is a VM extension, and its name depends on the operating system: `AzureMonitorLinuxAgent` here, `AzureMonitorWindowsAgent` on the SQL VM.
  4. Select `AzureMonitorLinuxAgent`. A pane opens with the status message `Plugin enabled`, **Handler status** `Ready` and **Automatic upgrade status** `Enabled`. Don't select **Disable automatic upgrade** or **Uninstall**. Close the pane.

  Verify that the row reads `Provisioning succeeded` with **Automatic upgrade status** `Enabled`.

  ![The extensions of sql001bmm1979: the AzureMonitorWindowsAgent row, version 1.46.1.0, Provisioning succeeded (A)](images/30-sql-extensions.png)

  5. Open `sql${NNN}${suffix}`, select **Extensions + applications** under **Settings**, and select `AzureMonitorWindowsAgent` (A). It's the same agent with a Windows build.

  ![The Identity page of web001bmm1979z1 with the System assigned tab (A) and Status On (B)](images/32-vm-identity.png)

  6. Open `web${NNN}${suffix}z1` again. In the left menu, under **Security**, select **Identity**.
  7. On the **System assigned** tab (A), read **Status** (B).

  Verify that **Status** is **On**.

  A managed identity is an identity that Azure creates for a resource, so the resource can authenticate to other Azure services without a stored password or key. A system-assigned identity is created with the VM and deleted with it ([What is managed identities for Azure resources?](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)). The agent uses it to authenticate to Azure Monitor, and the VMs from LAB03 and LAB04 have the system-assigned one ([Install and Manage the Azure Monitor Agent](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-manage)).

  You don't install the agent from the extension gallery. To see that, search the gallery for it.

  ![The extension gallery search for Azure Monitor with the search box (A) and the message No results were found (B)](images/29-vm-extension-gallery.png)

  8. Open `web${NNN}${suffix}z1` > **Extensions + applications** and select **Add**.
  9. In the search box (A), type `Azure Monitor`.

  Verify that the gallery returns no match for the agent and says `No results were found` (B). Close the gallery without installing anything.

  The agent gets onto a VM in the portal in two ways. VM Insights installs it with a default rule. Creating a data collection rule and adding VMs to it installs the agent if a VM doesn't have it yet, and associates the rule with each VM ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)). Step 13 does the second.

---

- [ ] 12. Read a data collection rule

  ![The Data collection rules list in Monitor with the three msvmi rules (A, B, C)](images/23-monitor-dcr-list.png)

  1. In the search box at the top of the portal, type `Monitor`, then select **Monitor** under **Services**.
  2. In the left menu, under **Settings**, select **Data Collection Rules**.
  3. Select the **Data collection rules** tab to list your three `msvmi-centralus-...` rules (A, B, C). VM Insights created them, one for each VM.
  4. Open `msvmi-centralus-web${NNN}${suffix}z1`. **Overview** shows `1` under **Data Sources** and `1` under **Connected resources**.
  5. Go back to the list and open `msvmi-centralus-sql${NNN}${suffix}`. In the left menu, select **Configuration** > **Resources**. The table lists the VM as an associated resource, with **Data flow status** `Passed initial checks`. A rule does nothing until it's associated with a machine.

  ![The Data sources page of the rule with the Performance Counters row (A) and the destination Log Analytics Workspaces, law-labuser001-bmm1979 (B)](images/25-dcr-msvmi-data-sources.png)

  6. Go back to the list, open `msvmi-centralus-web${NNN}${suffix}z1` and select **Configuration** > **Data sources**.
  7. The table has one row, `Performance Counters` (A), going to `law-labuser${NNN}-${suffix}` (B).
  8. Select the row. It collects one `Custom` counter group, the single counter `\VmInsights\DetailedMetrics`. That counter feeds the `InsightsMetrics` table you queried in step 8.
  9. Close the page without saving.

  Verify that you changed nothing and that the rule still lists one data source.

  If you see a teaching bubble, `Try out the new Resources view`, over the list: select **Maybe later**.

  A data collection rule says what to collect, how to process it and where to send it. The agent has no collection settings of its own. It retrieves the rules associated with its VM, applies them and checks for updates from time to time ([Azure Monitor Agent overview](https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-overview)). A rule is linked to a VM by an association: one rule can serve many VMs, and one VM can have several rules ([Data collection rules (DCRs) in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/data-collection-rule-overview)). A rule has data sources, which are the kinds of data to collect, and destinations, which are where the data goes.

---

## 5d. Collect Windows and Linux telemetry with data collection rules

The VM Insights rules collect performance counters only, with no Windows events and no Syslog. You now build one rule per operating system. The Windows rule collects performance counters and Windows event logs from the SQL VM, and the Linux rule collects performance counters and Syslog from the web VMs. The SQL service alert in 5g reads the Windows events.

- [ ] 13. Create the Windows rule for the SQL VM

  Start the wizard. In the search box at the top of the portal, type `Monitor`, select **Monitor** under **Services**, then select **Settings** > **Data Collection Rules** in the left menu. Select **Create** on the **Data collection rules** tab (the toolbar button can read **Create a data collection rule** on the **Overview** tab). The portal opens the new creation experience and shows a link to the classic one.

  ![The Basics tab filled in: Rule Name (A), Subscription and Resource Group (B), Region (C), Type of telemetry (D) and Next (E)](images/41-dcr-win-basics.png)

  On the **Basics** tab:

  1. Type `dcr-windows-labuser${NNN}` in **Rule Name** (A).
  2. Check **Subscription** and **Resource Group** (B). The resource group already reads `LAB-${LabUserXXX}`. Don't select **Create new**.
  3. Check that **Region** reads `(US) Central US` (C).
  4. Open the **Type of telemetry** list (D) and select `Agent-based - Windows`. The default is `Agent-based - Windows or Linux (most common)`.
  5. Leave **Data Collection Endpoint** and **Enable User Assigned Managed Identity** as they are.
  6. Select **Next** (E).

  The **Type of telemetry** list sets the rule's `kind`, and the kind decides which VMs you can add and which data sources you can pick ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)). `Agent-based - Windows` and `Agent-based - Linux` lock the rule to one operating system, and you can't change that after you create the rule. The **Help me choose** link next to the list compares the kinds. **Region** has to match the region of the workspace, which is Central US, because a rule can't send to a workspace in another region.

  You build one rule per operating system because Windows and Linux performance counter names can resolve to the same metric. If a rule that has no platform type holds both styles, the metric is collected twice. Windows counters belong in rules associated with Windows machines and Linux counters in rules associated with Linux machines ([Collect performance counters from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-performance)).

  A data collection endpoint (DCE) is a separate Azure resource with the URLs that agents use to fetch their rules and send data. The agent uses a public endpoint by default, so you need a DCE only if you connect through Azure Monitor private links, and you leave it empty here ([Data collection endpoints in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/data-collection/data-collection-endpoint-overview)). **Enable User Assigned Managed Identity** stays unticked: you need an identity only for the Storage, Event Hubs, Fabric and Azure Data Explorer destinations.

  ![The Select a scope pane with the sql001bmm1979 row ticked (A) and Apply (B)](images/43-dcr-win-resources-picker.png)

  On the **Resources** tab:

  1. Select **Add resources** to open the **Select a scope** pane.
  2. Under your subscription, expand your resource group `LAB-${LabUserXXX}`. Only `sql${NNN}${suffix}` is listed, because the rule's kind hides the Ubuntu VMs.
  3. Tick the checkbox of the row (A). Clicking the row text doesn't tick it, only the checkbox does.
  4. Select **Apply** (B).

  Verify that the table lists `sql${NNN}${suffix}` with the type `Virtual machine` and the location `Central US`, then select **Next**.

  ![The Performance Counters pane with the data source type (A), the four ticked groups CPU, Memory, Disk and Network (B) and Next: Destinations (C)](images/46-dcr-win-perf-groups.png)

  On the **Collect and deliver** tab, add the first data source:

  1. Select **Add new data source**. **Save** stays greyed out until the data source has a destination.
  2. Leave **Data source type** (A) on `Performance Counters`.
  3. Tick the groups **CPU**, **Memory**, **Disk** and **Network** (B). They start unticked.
  4. Check that each group shows all its counters: `CPU (10/10)`, `Memory (10/10)`, `Disk (18/18)` and `Network (8/8)`. If the **Disk** box doesn't tick on the first click, click it again.
  5. Select **Next: Destinations** (C).

  A performance counter is a numerical value that measures one aspect of the operating system ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)). The counters come in groups. The CPU group includes `\Processor Information(_Total)\% Processor Time`, and the Disk group includes `\LogicalDisk(_Total)\% Free Space` and `\LogicalDisk(_Total)\Free Megabytes`. Each counter samples every `60` seconds.

  ![The Destination tab with the destination type Log Analytics Workspaces (A), the workspace law-labuser001-bmm1979 (B) and Save (C)](images/47-dcr-win-perf-destination.png)

  6. Select **Add destination**. A destination is where the agent sends the data. The form opens with **Destination type** on `Azure Monitor Metrics`.
  7. Open the **Destination type** list (A) and select `Log Analytics Workspaces`, so you can query the counters with KQL. `Azure Data Explorer` and `Microsoft Fabric` are greyed out because `Managed identity must be enabled`.
  8. Check that the portal filled in `law-labuser${NNN}-${suffix}` (B), then select **Apply**.
  9. Select **Save** (C). Don't open the **Transform (optional)** tab.

  Verify that the **Collect and deliver** tab lists one row: `Performance Counters`, `Log Analytics Workspaces`, `law-labuser${NNN}-${suffix}`.

  Performance counters sent to a workspace land in the `Perf` table. They can go to Azure Monitor Metrics as well, which is the destination the form starts on ([Collect performance counters from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-performance)).

  ![The Windows Event Logs pane in Basic mode with the mode selector (A) and the Application, Security and System severity checkboxes (B)](images/48-dcr-win-eventlogs-basic.png)

  Add the second data source. Select **Add new data source** again. The **Data source type** now starts on `Windows Event Logs`.

  1. Leave all the **Basic** boxes (B) unticked, since you switch to Custom. In **Basic** mode only the severity levels you tick are collected.
  2. Open the **Event Log Selection Mode** list (A) and select `Custom`.

  ![The Custom mode with the Custom option (A), the System XPath (B) and the Application XPath (C)](images/49-dcr-win-eventlogs-custom.png)

  3. Copy the first XPath, paste it into the box under `Use XPath queries to filter event logs and limit data collection:`, and select **Add**:

  ```text
  System!*[System[(EventID=7036)]]
  ```

  4. Copy the second XPath, paste it into the same box, and select **Add**:

  ```text
  Application!*[System[(Level=1 or Level=2 or Level=3)]]
  ```

  Verify that both rows are listed under **Event logs** (B, C).

  XPath is a filter syntax for Windows events. An entry has the form `LogName!XPathQuery`, and a rule supports up to 20 of them ([Collect Windows events from virtual machine with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-windows-events)). The first entry keeps events from the System log with event ID 7036, which Windows logs when a service changes state. On this VM it reads `The SQL Server (MSSQLSERVER) service entered the stopped state` when the database service stops, which is what the alert in 5g looks for. The second entry keeps Critical (level 1), Error (2) and Warning (3) events from the Application log.

  5. Select **Next: Destinations** and **Add destination**. This time the form already starts on `Log Analytics Workspaces` and your workspace, and a banner says `This data source supports only one destination`.
  6. Select **Apply**, then **Save**. **Add destination** is greyed out once the one destination is in.

  A Windows event data source supports only one destination, and the events land in the `Event` table ([Collect Windows events from virtual machine with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-windows-events)).

  Verify that **Collect and deliver** lists both sources: `Performance Counters` and `Windows Event Logs`, each with `Log Analytics Workspaces` and `law-labuser${NNN}-${suffix}`.

  On the **Tags** tab, leave the tags empty, or add the lab tag `LabUser` = `${LabUserXXX}` if you want it. Select **Next**.

  ![The Review + create tab with the rule name (A), the resource (B), both data sources (C) and Create (D)](images/51-dcr-win-review.png)

  On the **Review + create** tab:

  1. Check that **Rule Name** (A) is `dcr-windows-labuser${NNN}`, the type of telemetry is `Agent-based - Windows` and the resource (B) is `sql${NNN}${suffix}`. Check that the two data sources (C), `Performance Counters` and `Windows Event Logs`, both go to `law-labuser${NNN}-${suffix}`.
  2. Select **Create** (D). The button becomes enabled after a few seconds.

  Verify that the page reads **Your deployment is complete** and select **Go to resource**.

  ![The Overview of dcr-windows-labuser001: the name (A), Data Sources 2 (B), Connected resources 1 (C) and Platform Type Windows (D)](images/53-dcr-win-overview.png)

  3. On **Overview**, check **Data Sources** (B), **Connected resources** (C) and **Platform Type** (D).
  4. In the left menu, select **Configuration** > **Data sources** and check the two rows. Select the Windows Event Logs row to see the XPath entries again, then close it without saving.

  Verify that **Data Sources** is `2`, **Connected resources** is `1` and **Platform Type** reads `Windows`.

  The SQL VM already had the agent, so no new extension appears. The agent fetches the new association and starts collecting, and data can take up to 5 minutes to reach the workspace. If a VM didn't have the agent, creating the rule and adding the VM would have installed it ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)).

---

- [ ] 14. Create the Linux rule for the two web VMs

  Start the wizard again. In **Monitor** > **Settings** > **Data Collection Rules**, select **Create** on the **Data collection rules** tab. The wizard has the same tabs as in step 13.

  ![The Basics tab filled in: Rule Name dcr-linux-labuser001 (A), Subscription and Resource Group (B), Region (C), Type of telemetry Agent-based - Linux (D) and Next (E)](images/61-dcr-linux-basics.png)

  On the **Basics** tab:

  1. Type `dcr-linux-labuser${NNN}` in **Rule Name** (A).
  2. Check **Subscription** and **Resource Group** (B) and **Region** (C).
  3. Open the **Type of telemetry** list (D) and select `Agent-based - Linux`. The default is `Agent-based - Windows or Linux (most common)`.
  4. Select **Next** (E).

  ![The Select a scope pane with web001bmm1979z1 and web001bmm1979z2 ticked (A) and Apply (B)](images/62-dcr-linux-resources-picker.png)

  On the **Resources** tab:

  1. Select **Add resources**.
  2. Under your subscription, expand your resource group `LAB-${LabUserXXX}`.
  3. Tick the checkboxes of `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2` (A). The Linux kind hides the SQL VM here, as the Windows kind hid the Ubuntu VMs. A row click doesn't tick a VM: use the checkbox.
  4. Select **Apply** (B).

  Verify that both VMs are listed with the type `Virtual machine`, then select **Next**.

  ![The Performance Counters pane with the groups CPU, Memory, Disk and Network ticked (A), System and Process unticked (B) and Next: Destinations (C)](images/64-dcr-linux-perf-groups.png)

  On the **Collect and deliver** tab, add the first data source:

  1. Select **Add new data source**. If **Data source type** starts on `Linux Syslog`, switch it to `Performance Counters` first.
  2. Tick **CPU**, **Memory**, **Disk** and **Network** (A). They start unticked. Leave **System** and **Process** unticked (B).
  3. Check the counts: `CPU (7/7)`, `Memory (11/11)`, `Disk (11/11)` and `Network (8/8)`.
  4. Select **Next: Destinations** (C).
  5. Select **Add destination**, choose `Log Analytics Workspaces` in **Destination type** (the default is `Azure Monitor Metrics`), and check that the portal filled in `law-labuser${NNN}-${suffix}`.
  6. Select **Apply**, then **Save**.

  Verify that **Collect and deliver** lists `Performance Counters`, `Log Analytics Workspaces`, `law-labuser${NNN}-${suffix}`.

  ![The Linux Syslog pane: the data source type (A), the minimum-level control (B) and the grid of facilities with a log level per facility (C)](images/66-dcr-linux-syslog-grid.png)

  Add the second data source. Select **Add new data source** again. The **Data source type** (A) now starts on `Linux Syslog`. Syslog is the event logging protocol that Linux uses: applications send it messages, and each message has a facility, which is a category such as `auth` or `daemon`, and a severity level ([Collect Syslog events from virtual machine client with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-syslog)). The grid (C) has 25 facilities, `LOG_ALERT` to `LOG_UUCP`, and every row starts unticked at `LOG_DEBUG`. You pick a minimum log level for each facility, or `None` to collect no events for it, and all logs of the selected severity level and higher are collected. The levels, from least to most severe, are Debug, Info, Notice, Warning, Error, Critical, Alert and Emergency.

  The rule collects `LOG_AUTH`, `LOG_AUTHPRIV` and `LOG_DAEMON` at `LOG_WARNING` and up. The first two are the authentication facilities, and `daemon` messages come from services that log warnings or worse. That keeps sign-in problems and service problems on the web VMs without the debug noise.

  A facility you leave untouched stays at `LOG_DEBUG`, which collects every level. If you set only three facilities and save, the portal stores the other 22 as a second data source at all levels. So you set every facility, as follows.

  ![The grid with LOG_AUTH (A), LOG_AUTHPRIV (B) and LOG_DAEMON (C) ticked at LOG_WARNING](images/67-dcr-linux-syslog-configured.png)

  1. Tick `LOG_AUTH`, `LOG_AUTHPRIV` and `LOG_DAEMON` (A, B, C).
  2. Open **Set minimum log level for selected facilities** and select `LOG_WARNING`. Selecting a level applies it to the ticked rows and then clears the ticks.

  Verify that the three rows show `LOG_WARNING`.

  ![The grid before the fix: LOG_ALERT and LOG_AUDIT at LOG_DEBUG (A), LOG_AUTH and LOG_AUTHPRIV at LOG_WARNING (B), LOG_DAEMON at LOG_WARNING (C)](images/73-syslog-before-fix.png)

  3. Look at the other facilities. They still read `LOG_DEBUG` (A), which means every message of those facilities is collected.
  4. Tick every facility except `LOG_AUTH`, `LOG_AUTHPRIV` and `LOG_DAEMON`. Scroll the grid and click the checkboxes one by one with the mouse. Keyboard navigation doesn't work in the grid.
  5. Open **Set minimum log level for selected facilities** and select `None`.

  ![The grid after the fix: LOG_AUTH and LOG_AUTHPRIV (B) and LOG_DAEMON (D) at LOG_WARNING and the other facilities at None (A, C, E)](images/76-syslog-after-fix.png)

  Verify that only the three facilities show `LOG_WARNING` (B, D) and that all others show `None` (A, C, E).

  If you see that **None** was already the displayed value and nothing changes: pick another level first and then `None`.

  6. Select **Next: Destinations** and **Add destination**. The banner says `This data source supports only one destination`, and the form already starts on `Log Analytics Workspaces` with your workspace.
  7. Select **Apply**, then **Save**. Syslog data goes only to a Log Analytics workspace, into the `Syslog` table ([Collect Syslog events from virtual machine client with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-syslog)).

  Verify that **Collect and deliver** lists both sources: `Performance Counters` and `Linux Syslog`, each with `Log Analytics Workspaces` and `law-labuser${NNN}-${suffix}`.

  On the **Tags** tab, leave the tags empty and select **Next**.

  ![The Review + create tab with the rule name (A), both VMs (B), the data sources (C) and Create (D)](images/69-dcr-linux-review.png)

  On the **Review + create** tab:

  1. Check that **Rule Name** (A) is `dcr-linux-labuser${NNN}`, the type of telemetry is `Agent-based - Linux` and the resources (B) are `web${NNN}${suffix}z1` and `web${NNN}${suffix}z2`. Check that `Performance Counters` and `Linux Syslog` (C) both go to `law-labuser${NNN}-${suffix}`.
  2. Select **Create** (D).

  Verify that the page reads **Your deployment is complete** and select **Go to resource**.

  ![The Overview of dcr-linux-labuser001 with Data Sources and Connected resources (A), Platform Type Linux (B) and View data sources (C)](images/70-dcr-linux-overview.png)

  3. On **Overview**, check **Data Sources** and **Connected resources** (A) and **Platform Type** (B).
  4. Select **View data sources** (C), or **Configuration** > **Data sources** in the left menu.

  Verify that **Data Sources** is `2` (A), **Platform Type** is `Linux` (B), **Connected resources** is `2` (A), and that the rule lists one `Performance Counters` row and one `Linux Syslog` row, nothing else.

  The ticks in the facility grid only help you select rows. The portal clears them each time you open an existing rule, so they don't show which facilities the rule collects. The `facilityNames` property in the rule's JSON does ([Collect Syslog events from virtual machine client with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection-syslog)).

  5. Go back to the rule's **Overview** and select **JSON View**, or open the rule's **Export template**, and read `dataSources.syslog`.

  Verify that it holds one entry with `facilityNames` of `auth`, `authpriv` and `daemon` and `logLevels` of `Warning`, `Error`, `Critical`, `Alert` and `Emergency`.

  6. Go back to **Monitor** > **Data Collection Rules** and open the **Data collection rules** tab.

  Verify that the list shows your two new rules next to the three `msvmi-...` rules.

  If you see only the `msvmi` rules in the list: select **Refresh** after a minute.

---

- [ ] 15. Check that the data arrives

  The agents pick up a new rule within minutes, and data can take up to 5 minutes to reach the workspace ([Collect guest log data from virtual machines with Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/vm/data-collection)). Each table appears after its first records, so wait and run a query again if it is empty.

  1. In the search box at the top of the portal, type `Log Analytics workspaces`, select **Log Analytics workspaces** under **Services**, and select `law-labuser${NNN}-${suffix}`.
  2. Select **Logs** in the left menu. Close the **Queries hub** dialog if it opens. The editor stays in `KQL mode` from step 8.
  3. Select all the text in the editor, paste the first query, and select **Run**:

  ```kql
  Perf
  | where TimeGenerated > ago(30m)
  | summarize Samples = count() by Computer, ObjectName
  | order by Computer asc
  ```

  Verify that `sql${NNN}${suffix}` shows `Processor Information`, `Memory`, `LogicalDisk` and `Network Interface` objects. The Windows rule's counters land in `Perf`. The Linux rule's counters land there too, under their Linux object names, once the web VMs have sent a sample.

  4. Replace the text with the second query and select **Run**:

  ```kql
  Event
  | where TimeGenerated > ago(1h)
  | summarize Events = count() by Computer, EventLog, EventID
  | order by Events desc
  ```

  Verify that `sql${NNN}${suffix}` returns `System` events with ID `7036`, and possibly `Application` events. Only the two XPath entries of your rule were collected.

  5. Replace the text with the third query and select **Run**:

  ```kql
  Syslog
  | where TimeGenerated > ago(1h)
  | summarize Messages = count() by Computer, Facility, SeverityLevel
  | order by Messages desc
  ```

  Verify that only the web VMs appear and that every row has a facility of `auth`, `authpriv` or `daemon`. The `daemon` rows come from services such as `systemd` that log warnings or worse. A VM that has logged nothing at warning level since the rule applied returns no rows.

---

## 5e. Track configuration changes

Change Tracking and Inventory watches the configuration inside a VM. It tracks file changes, registry keys, installed software and Windows services or Linux daemons, and keeps an inventory of installed software and operating system details. It runs on the Azure Monitor Agent. When you enable it, the portal creates a data collection rule for it. Change records go to the `ConfigurationChange` table of your workspace and inventory to `ConfigurationData` ([What is Azure Change Tracking and Inventory?](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/overview-monitoring-agent)).

- [ ] 16. Enable Change Tracking and Inventory on the SQL VM

  ![The Operations group of the SQL VM menu with Change tracking (A) and the Stay up-to-date pane with the Data Collection Rule dropdown (B)](images/80-ct-menu.png)

  1. In the search box at the top of the portal, type `Virtual machines`, select **Virtual machines** under **Services**, and select `sql${NNN}${suffix}`.
  2. In the left menu, under **Operations**, select **Change tracking** (A). The pane **Stay up-to-date with all changes** opens with the card **Enable change tracking and inventory feature with AMA** ([Quickstart: Enable Azure Change Tracking and Inventory by using the Azure portal](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/quickstart-monitor-changes-collect-inventory-azure-change-tracking-inventory)).
  3. Open the **Data Collection Rule** dropdown (B) and select `New Default Data Collection Rule`. Its default settings track Files, Windows Registry, Windows Services, Linux Daemons and Software Inventory.
  4. The **Log Analytics Workspace** list stays greyed out until you choose a rule. Then select `law-labuser${NNN}-${suffix}`, the only entry.

  The portal names the new rule itself, with a name like `ct-dcr-1684944791-54522041`. There's no name field here.

  ![The pane ready to enable: the new default rule (A), Enable (B) and the status text (C)](images/82-ct-ready-to-enable.png)

  5. Check that the pane reads `New Default Data Collection Rule` (A) and that the status strip says `Ready to enable` (C).
  6. Select **Enable** (B). The fields grey out and the strip reads `Please do not navigate away as the deployment is under progress.`

  Onboarding takes two to three minutes ([Quickstart: Enable Azure Change Tracking and Inventory by using the Azure portal](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/quickstart-monitor-changes-collect-inventory-azure-change-tracking-inventory)).

  Verify that the strip turns green and reads `Onboarded!! Kindly refresh the browser`.

  If you see `Onboarded!! Kindly refresh the browser` and the blade doesn't redraw after a refresh of the same URL: go to another menu item of the VM and come back.

  ![The Change tracking blade of the SQL VM with Settings (A) and the message No changes detected (B)](images/84-ct-sql-blade.png)

  7. Select **Change tracking** in the left menu again.

  Verify that the blade shows **Settings** (A) and a chart area. It says `No changes detected` (B) until the first inventory scan completes.

---

- [ ] 17. Enable it on the web VMs and read the rule

  ![The Change tracking pane of web001bmm1979z1 with the existing rule ct-dcr-... selected (A) and Enable (B)](images/85-ct-web-enable.png)

  1. Open `web${NNN}${suffix}z1` from **Virtual machines** and select **Operations** > **Change tracking**.
  2. Open the **Data Collection Rule** dropdown and select the rule the portal created for the SQL VM, `ct-dcr-...` (A), not `New Default Data Collection Rule`. The workspace fills in `law-labuser${NNN}-${suffix}` and stays greyed out.
  3. Select **Enable** (B). A **View DCR details** link appears next to the rule when the pane turns green.
  4. Repeat steps 1 to 3 on `web${NNN}${suffix}z2`.

  Verify that each web VM shows `Onboarded!! Kindly refresh the browser`. Reusing the rule means one place defines what is tracked on all three VMs, and one rule serves both operating systems.

  ![The Overview of the ct-dcr rule: the name (A), Connected resources 3 (B) and View data sources (C)](images/86-ct-dcr-overview.png)

  5. Open **Monitor** > **Settings** > **Data Collection Rules**, open the **Data collection rules** tab, and open the `ct-dcr-...` rule.
  6. On **Overview**, check **Connected resources** (B).

  Verify that **Connected resources** is `3` (B) and **Platform Type** is `All`. The associations are named `dcra-default0`.

  7. In the left menu, select **Configuration** > **Data sources**. The rule has four `CTDataSource` rows, two for Windows and two for Linux, each tagged `Managed by Change Tracking`. A banner tells you to make changes from the Change Tracking blade, not here. Don't change anything.

  ![The VM extensions list of sql001bmm1979 with the ChangeTracking-Windows row, version 2.42.0.0, Provisioning succeeded (A)](images/92-ct-extension-windows.png)

  ![The VM extensions list of web001bmm1979z1 with the ChangeTracking-Linux row, version 2.42.0.0, Provisioning succeeded (A)](images/93-ct-extension-linux.png)

  8. Open `sql${NNN}${suffix}` > **Settings** > **Extensions + applications**, and then `web${NNN}${suffix}z1` > **Settings** > **Extensions + applications**.

  Verify that `ChangeTracking-Windows` (A) and `ChangeTracking-Linux` (A) appear with `Provisioning succeeded`, next to the Azure Monitor agent. Change Tracking and Inventory needs extension version 2.20.0.0 or later ([What is Azure Change Tracking and Inventory?](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/overview-monitoring-agent)).

---

- [ ] 18. See what is tracked by default

  1. Open the **Change tracking** blade of a VM, for example `sql${NNN}${suffix}`, and select **Settings** (A in the image of step 16). The **Data Collection Rule Configuration** page opens with the chip `Data collection rule : ct-dcr-...`.
  2. Open each tab in turn.

  ![The Linux Files tab (A) with the path /etc/.*.conf enabled (B)](images/88-ct-settings-linux-files.png)

  The **Linux Files** tab (A) tracks `/etc/.*.conf` by default (B). The **Windows Files** tab is empty.

  The **Windows Registry** tab lists 17 preconfigured keys, all `Disabled`. To track one, you enable it ([What is Azure Change Tracking and Inventory?](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/overview-monitoring-agent)).

  ![The Windows Services tab (A) with a collection frequency slider at 30 minutes (B)](images/90-ct-settings-windows-services.png)

  The **Windows Services** tab (A) has a frequency slider from 10 to 30 minutes, at 30 minutes (B). The service list is polled on that interval. The alert for the SQL service in 5g reads the event log instead, where each state change is recorded as an event.

  The **File Content** tab stores the contents of changed files in a storage account, so you can compare before and after. It has none yet. To detect a file change, the service compares SHA256 hashes of the files with the ones from the previous scan ([What is Azure Change Tracking and Inventory?](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/overview-monitoring-agent)). The portal doesn't show the scan frequency for files, registry, software or inventory. Linux files are scanned every 15 minutes, which is why step 19 waits that long ([Support matrix and regions for Azure Change Tracking and Inventory](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/change-tracking-inventory-support-matrix)).

  Verify that you changed nothing, and leave the page without saving.

---

- [ ] 19. Make a change and find it

  1. Connect to `web${NNN}${suffix}z1` with Bastion, the way you did in LAB04 step 17.
  2. In the SSH session, create a file that matches the default Linux path `/etc/.*.conf`:

  ```bash
  echo "# LAB05 change tracking test" | sudo tee /etc/lab05-change.conf
  ```

  3. Wait about 15 minutes. Linux files are scanned every 15 minutes (step 18).
  4. Open `law-labuser${NNN}-${suffix}` > **Logs**, replace the text in the editor with this query, and select **Run**:

  ```kql
  ConfigurationChange
  | where TimeGenerated > ago(1d)
  | where ConfigChangeType == 'Files'
  | project TimeGenerated, Computer, ConfigChangeType, ChangeCategory, FileSystemPath
  | order by TimeGenerated desc
  ```

  Verify that a row for `/etc/lab05-change.conf` on `web${NNN}${suffix}z1` appears with `ConfigChangeType` `Files` and `ChangeCategory` `Added`. The same table also holds the `Daemons` and `WindowsServices` changes that the scans found on all three VMs, and if you change a line in the file and run the query again later, the next row says `Modified`.

  The default path `/etc/.*.conf` covers `.conf` files in `/etc`. Change Tracking accepts wildcards in the last segment of a path, such as `/etc/*.conf` ([Support matrix and regions for Azure Change Tracking and Inventory](https://learn.microsoft.com/en-us/azure/azure-change-tracking-inventory/change-tracking-inventory-support-matrix)).

  ![The ConfigurationChange query returning the Added row for the file change (A)](images/94-ct-change-query.png)

  5. The `FileSystemPath` column is the last one, so scroll the results to the right or expand the row to see `/etc/lab05-change.conf` and the computer name.

---

## 5f. Draw a dashboard from the workspace

Grafana is an open-source tool for building dashboards, and Azure Monitor has a Grafana dashboard editor built into the portal. A dashboard is a page of panels, and each panel runs one query and draws the result as a chart or a table. You build four panels that read the telemetry from 5b to 5d out of your Log Analytics workspace with KQL, so the CPU, free disk space, heartbeat and service events of all three VMs are on one page. A saved dashboard is an Azure resource in your resource group ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)).

- [ ] 20. Start a new dashboard

  ![The Monitor menu with Dashboards with Grafana marked (A)](images/100-gf-monitor-menu.png)

  1. In the search box at the top of the portal, type `Monitor`, then select **Monitor** under **Services**.
  2. In the left menu, select **Dashboards with Grafana** (A). It sits between **Workbooks** and **Insights**.

  Verify that the page title reads **Monitor | Dashboards with Grafana | Gallery**.

  ![The gallery with the New drop-down open: New (A) and New dashboard (B), next to Import](images/101-gf-new-menu.png)

  3. The **Gallery** lists dashboards Azure ships, tagged `Azure-managed`, for example for Storage accounts, Key Vaults and Kubernetes. They're pre-provisioned for frequently used Azure resources and update automatically ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)).
  4. Open the **New** menu (A) and select **New dashboard** (B).
  5. Select **Add visualization** on the empty dashboard.

  ![The Select data source dialog with Azure Monitor marked default (A), next to Azure Data Explorer and TestData](images/103-gf-select-datasource.png)

  6. In the **Select data source** dialog, choose `Azure Monitor` (A, the default).
  7. In the editor, open the **Service** list and choose `Logs`. The default is `Metrics`.

  Verify that the query row reads **Service: Logs** and that its **Resource** box is still empty.

  A data source is where a panel gets its data, and Azure Monitor, Azure Data Explorer and Prometheus are the supported ones ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)). The Azure Monitor data source reads several kinds of data and **Service** picks one. `Logs` runs KQL against a Log Analytics workspace, where your VM telemetry is. `Azure Resource Graph` is in the same list, so a panel can chart the queries from 5a too.

---

- [ ] 21. Build the CPU panel

  ![The Select a resource dialog with law-labuser001 in the search box (A), the workspace row ticked (B) and Apply (C)](images/105-gf-logs-resource-picker.png)

  1. Next to **Resource**, select **Select a resource** to open the dialog.
  2. In the search box (A), type `law-labuser${NNN}` and press Enter. Two rows come back: a `ChangeTracking(law-labuser${NNN}-${suffix})` solution of the type `Solutions` and your workspace.
  3. Tick the row `law-labuser${NNN}-${suffix}` of type `Log Analytics workspaces` (B). Don't pick the `ChangeTracking(...)` solution. A note appears: `You may only choose items of the same resource type.`
  4. Select **Apply** (C).

  Verify that the **Resource** chip reads `law-labuser${NNN}-${suffix}`.

  The **Resource** is what the query runs against, here the workspace, so the KQL can read any table in it. Anyone who opens the dashboard needs access to that data. For Azure Monitor data that's the **Monitoring Reader** role, and you already have it through **Owner** on your resource group ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)).

  ![The KQL box with the CPU query (A)](images/106-gf-kql-panel1.png)

  5. Click in the empty KQL box (A) and paste this query:

  ```kql
  InsightsMetrics
  | where Namespace == 'Processor' and Name == 'UtilizationPercentage'
  | summarize AvgCpu = round(avg(Val), 1) by Computer, bin(TimeGenerated, 5m)
  | order by TimeGenerated asc
  ```

  6. Select **Refresh** at the top right of the editor. Shift+Enter doesn't run the query.

  Verify that the preview draws a chart with one series, `AvgCpu`.

  The query takes the guest CPU counter that VM Insights writes to `InsightsMetrics` (step 8), averages it for each VM, and puts each average in a 5-minute bucket: `bin(TimeGenerated, 5m)` rounds every timestamp down to a 5-minute boundary, so the chart has one point per VM per 5 minutes instead of one per sample.

  **Time-range** next to the **Resource** box is on `Dashboard`. The query then covers whatever the time picker at the top right of the editor says, `Last 6 hours` by default, so the KQL has no time filter of its own.

  ![The Format as list open: the list (A) and Time series (B)](images/107-gf-format-as.png)

  7. Scroll down in the query pane to **Format as**. It defaults to `Log`, which merges all VMs into one line.
  8. Open **Format as** (A) and choose `Time series` (B), which draws one line per VM.

  If you see `Data is missing a time field` or `Data is missing a number field` in the preview, **Format as** and the visualization disagree. A time series panel needs `Time series` in both places, and a table panel needs `Table` in both. On a table panel you can also select **Switch to table** in the message.

  9. In the right pane, select **Change** next to the visualization name, open the **All visualizations** tab and choose `Time series`.

  ![The finished panel: the visualization Time series (A), the title CPU by VM (%) (B) and Format as Time series (C)](images/109-gf-panel1-final.png)

  10. In the right pane under **Panel options**, set the **Title** (B) to `CPU by VM (%)`. The default is `New panel`.
  11. Select **Refresh**, then **Back to dashboard**.

  Verify that the chart has three lines, one per VM, and that **Format as** reads `Time series` (C). The dashboard is now in edit mode.

---

- [ ] 22. Add three table panels

  1. In the edit-mode toolbar, select **Add** > **Add Visualization**.
  2. The new panel starts with the Azure Monitor data source, with no data source dialog. Set **Service** to `Logs`, select **Select a resource**, and pick `law-labuser${NNN}-${suffix}` as in step 21.
  3. Do the settings below for each panel, then select **Refresh** and **Back to dashboard**. New panels land at the top of the dashboard, and you can drag them into place later.

  Each of these results is a list of rows with no trend to draw, so each panel is a table.

  ![The Disk free space panel as a Table (A) with the title (B) and Format as Table (C)](images/111-gf-panel2-disk.png)

  The second panel shows free disk space. It's the measure the disk alert in 5g uses: the `FreeSpacePercentage` counter from `LogicalDisk` in `InsightsMetrics`, with the disk name taken out of the `Tags` column.

  1. Paste this query into the KQL box:

  ```kql
  InsightsMetrics
  | where Namespace == 'LogicalDisk' and Name == 'FreeSpacePercentage'
  | extend Disk = tostring(parse_json(Tags)['vm.azm.ms/mountId'])
  | summarize FreePct = round(avg(Val), 1) by Computer, Disk
  ```

  2. Set **Format as** (C) to `Table`. The default is `Log`.
  3. Change the visualization (A) to `Table`. The default is `Time series`.
  4. Set the **Title** (B) to `Disk free space (%)`.

  Verify that the panel shows the columns `Computer`, `Disk` and `FreePct`, one row per disk.

  ![The Minutes since last heartbeat panel as a Table (A) with the title (B) and Format as Table (C)](images/112-gf-panel3-heartbeat.png)

  The third panel shows how many minutes ago each VM last sent a heartbeat (step 8). A VM that's off, or whose agent has stopped, has a number here that keeps growing.

  1. Paste this query into the KQL box:

  ```kql
  Heartbeat
  | summarize LastSeen = max(TimeGenerated) by Computer
  | extend MinutesAgo = datetime_diff('minute', now(), LastSeen)
  | project Computer, MinutesAgo
  ```

  2. Set **Format as** (C) to `Table`.
  3. Change the visualization (A) to `Table`.
  4. Set the **Title** (B) to `Minutes since last heartbeat`.

  Verify that the panel lists the three VMs with `MinutesAgo` close to 0.

  ![The Windows service state changes panel as a Table (A) with the title (B) and Format as Table (C)](images/113-gf-panel4-services.png)

  The fourth panel lists the events the Windows rule from step 13 collects when a service changes state: event 7036 in the System log, one row each time a Windows service starts or stops.

  1. Paste this query into the KQL box:

  ```kql
  Event
  | where EventLog == 'System' and EventID == 7036
  | project TimeGenerated, Computer, RenderedDescription
  | order by TimeGenerated desc
  ```

  2. Set **Format as** (C) to `Table`. The default is `Log`.
  3. Change the visualization (A) to `Table`. The default is `Time series`.
  4. Set the **Title** (B) to `Windows service state changes`.

  Verify that the panel shows the columns `TimeGenerated`, `Computer` and `RenderedDescription`. The SQL service alert in 5g reads the same event.

---

- [ ] 23. Save and share the dashboard

  1. Leave the time picker at the top right on `Last 6 hours`. Every panel follows it, because each one has **Time-range** on `Dashboard`.

  ![The Save dashboard As pane: the title dash-labuser001-vm-health (A), the resource group LAB-LabUser001 (B) and Save (C)](images/116-gf-save-as.png)

  2. In the toolbar, select **Save As** to open the **Save dashboard As** pane ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)).
  3. Type `dash-labuser${NNN}-vm-health` in **Title** (A). The default is `Dashboard-<date>-<time>`.
  4. Open **Resource Group** (B) and select `LAB-${LabUserXXX}`. **Save** stays greyed out until you choose one.
  5. Select **Save** (C), then **Yes** to open the saved dashboard. If the dashboard stays in edit mode, select **Exit Edit**.

  ![The saved dashboard in view mode with its title (A) and the Share button (B)](images/117-gf-dashboard-saved.png)

  Verify that the page title reads `dash-labuser${NNN}-vm-health` (A) and that all four panels show data. The saved dashboard is a resource of type `Microsoft.Dashboard/dashboards` in your resource group, tagged `GrafanaDashboardResourceType: Azure Monitor`.

  6. Select **Share** (B) to open the **Share dashboard** pane.
  7. Select **Manage Sharing Options** to open the dashboard's **Access control (IAM)** page. You share a dashboard with role assignments: **Reader** to view it and **Contributor** to edit it. The person you share it with also needs **Monitoring Reader** to see the Azure Monitor data in the panels ([Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)). You don't change anything here.
  8. Go back to the dashboard, open a panel's menu and select **Inspect** > **Query**.

  Verify that the request shows your KQL and the data source `grafana-azure-monitor-datasource` with the uid `azure-monitor`, and that the response status is `200`. That's the panel running its query against the workspace.

  > **Would you like to know more?** [Use Azure Monitor dashboards with Grafana](https://learn.microsoft.com/en-us/azure/azure-monitor/visualize/visualize-use-grafana-dashboards)

---

## 5g. Create the action group and alert rules

An alert rule watches one signal and checks it against a condition on a schedule. A signal is data Azure Monitor already has: a metric, the result of a log query, or an event in the activity log. When the condition is met, the rule fires an alert. That's a record you see under **Monitor** > **Alerts**, and it calls an action group, a saved list of what Azure does next, such as sending an email. You make the group once and every rule points at it ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)).

The type of rule follows from where the data is. The free disk space and the SQL Server service events are guest data that you collected into the workspace, so those two rules are log search alerts: a KQL query that runs on a schedule. CPU percentage is a metric Azure measures for every VM, so it gets a metric alert. Switching a VM off is an operation Azure records in the activity log, so that rule is an activity log alert and fires when a matching event is recorded.

Every rule except the activity log one also has a severity, a label from `Sev0` (`Critical`) to `Sev4` (`Verbose`) ([Azure Monitor alerts in Azure SRE Agent](https://learn.microsoft.com/en-us/azure/sre-agent/azure-monitor-alerts)). The disk and CPU rules are `2 - Warning`, because the VM is still working. The SQL rule is `1 - Error`, because the store can't list products while the service is down. LAB06 filters on severity.

You create the action group first, then five alert rules that use it.

- [ ] 24. Create the action group

  ![The Monitor Alerts page with the Action groups button marked (A)](images/120-ag-alerts-overview.png)

  1. In the search box at the top of the portal, type `Monitor`, then select **Monitor** under **Services**.
  2. In the left menu, select **Alerts**.
  3. Select **Action groups** (A).

  ![The empty Action groups page with the Create button (A)](images/121-ag-list-empty.png)

  4. Select **Create** (A).

  ![The Basics tab filled in: Resource group (A), Region Global (B), Action group name (C), Display name (D) and Next: Notifications (E)](images/123-ag-basics-filled.png)

  5. Open **Resource group** (A) and select `LAB-${LabUserXXX}`. Don't select **Create new**.
  6. Open **Region** (B) and select `Global` from the **Other** group. The default is `(US) East US`.
  7. Type `ag-labuser${NNN}` in **Action group name** (C) and `labuser${NNN}` in **Display name** (D).
  8. Select **Next: Notifications** (E).

  The display name replaces the full group name in notifications and is limited to 12 characters, and `labuser${NNN}` is 10 ([Action groups](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/action-groups)). Global means Azure decides where the group is stored, keeps it in at least two regions and can process its actions in any region, so one region going down doesn't stop it. Regional processing is for when the actions must stay inside one geography.

  ![The Email/SMS pane with Email ticked and LabUser001@msftlabs.org entered (A) and OK (B)](images/125-ag-notif-email-pane.png)

  9. Open the **Notification type** list and choose `Email/SMS message/Push/Voice`. A pane opens on the right.
  10. Tick **Email** and enter your lab user's address, `${LabUserXXX}@msftlabs.org` (A). Leave the other three options unticked.
  11. Leave **Enable the common alert schema** on `No`, and select **OK** (B).
  12. In the grid row, type `email-labuser${NNN}` in the **Name** box.

  Verify that the row reads `email-labuser${NNN}` with `Email` in the **Selected** column.

  An email address must be verified with a one-time passcode within 30 minutes of saving the action group, and until it is verified the receiver can't get alert or test notifications. The verification persists across all past and future action groups in the same tenant ([Action groups](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/action-groups)). The mail comes from `azureemail-noreply@microsoft.com`. LAB06's agent reads the alerts from Azure Monitor itself, not from this mail, so leaving the verification pending doesn't affect it. The common alert schema is one payload format shared by all alert types, and you leave it off because this group only sends an email.

  13. Select **Next: Actions**.
  14. Leave the **Action type** row empty.
  15. Select **Next: Tags**.

  The **Actions** tab is for automated actions such as a webhook, an Azure Function or a Logic App. The email is a notification, which you already set on the previous tab.

  16. Type `LabUser` in **Name**, pick the suggested entry if one appears, and type `${LabUserXXX}` in **Value**, picking the suggestion in the same way.
  17. Select **Next: Review + create**.

  ![The Review + create tab: the basics (A), the notification (B) and Create (C)](images/129-ag-review-create.png)

  18. Check the review (A, B) and select **Create** (C).

  Verify that the notification reads **Action group created successfully**. The wizard returns to the list without a deployment page, and the new group can take a moment to show up: select **Refresh** if the list is still empty.

  ![The Overview of ag-labuser001: the Email notification email-labuser001 with verification Pending (A)](images/132-ag-overview.png)

  19. Open `ag-labuser${NNN}` in the list.

  Verify that the card shows one notification of type `Email` whose **Email verification** is `Pending` (A), with a **Resend** link, until you enter the passcode from the mail.

  > **Would you like to know more?** [Create and manage action groups in Azure Monitor](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/action-groups)

---

- [ ] 25. Alert when a disk runs low

  A log search alert runs a KQL query against the workspace on a schedule and fires when the result meets a condition. This query returns a row for every disk with less than 10 percent free space, so any row means a disk is low. The lab treats 10 percent as low. Change the number in the query if you want an earlier warning.

  1. In **Monitor** > **Alerts**, open the **Create** menu and select **Alert rule**. The **Select a resource** pane opens on top of the wizard.
  2. In the pane, under your subscription, expand your resource group `LAB-${LabUserXXX}`.
  3. Tick the Log Analytics workspace `law-labuser${NNN}-${suffix}`. As soon as you tick it, every other row greys out, because one rule covers one resource type.
  4. Select **Apply**, then **Next: Condition**.

  Verify that the **Scope** tab lists the workspace with your resource group in the **Hierarchy** column.

  5. On **Condition**, open the **Signal name** list and choose **Custom log search**. A **Logs** pane opens on top of the wizard.

  ![The log query editor with the disk query (A), Run (B) and an empty result (C)](images/155-disk-query.png)

  6. In the **Logs** pane, open the mode list and select **KQL mode** if the editor opens in **Simple mode**.
  7. Paste the query into the editor (A):

  ```kql
  InsightsMetrics
  | where Namespace == 'LogicalDisk' and Name == 'FreeSpacePercentage'
  | extend Disk = tostring(parse_json(Tags)['vm.azm.ms/mountId'])
  | summarize FreePct = round(avg(Val), 1) by Computer, Disk
  | where FreePct < 10
  ```

  8. Select **Run** (B).

  Verify that the result is empty (C), with the message `No results found from the last 24 hours`. No disk is below 10 percent free: `C:` on the SQL VM has about 74 percent free, and the other disks have more than 78 percent free.

  9. Select **Continue Editing Alert**. The pane closes and the **Condition** tab holds the query, with a line saying that the query returns no Azure resource ID column, so the alert fires on the entire rule scope.

  The scope of this rule is the workspace, and a result without an Azure resource ID column can't point at a VM, so one alert would cover the whole workspace. Items 12 and 13 split it by `Computer` and `Disk` instead.

  ![The measurement and split by dimensions: Measure Table rows and Count (A), the dimension Computer (B), the dimension Disk (C) and the threshold 0 (D)](images/157-disk-dimensions.png)

  10. On the **Condition** tab, scroll to **Measurement** and **Split by dimensions**.
  11. Open **Aggregation granularity** and select `15 minutes`. The default is `5 minutes`.
  12. Under **Split by dimensions**, in the first empty row open **Select dimension** and choose `Computer`. Tick **Include all future values**.
  13. In the next row choose `Disk` and tick **Include all future values**. A blue note says that there are currently no values in the `Computer` and `Disk` dimensions and that the rule will monitor them when they appear.
  14. Under **Alert logic**, type `0` in **Threshold value** (D).

  Dimensions are columns from the query result. The rule groups the rows by their values and checks each group on its own, so splitting by `Computer` and `Disk` gives one alert for each VM and disk, such as a low `/` on one web VM, instead of one for the whole workspace. **Include all future values** covers VMs and disks that appear later. The blue note appears because the query returns no rows, so there are no values to list ([Create or edit a log search alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-log-alert-rule)).

  ![The Alert logic section: the threshold 0 (A), Frequency of evaluation 5 minutes (B) and Evaluation period 15 minutes (C)](images/156-disk-condition.png)

  15. Open **Frequency of evaluation** (B) and select `5 minutes`.
  16. Open **Advanced options** and read **Number of violations** and **Evaluation period** (C).

  Verify that **Frequency of evaluation** reads `5 minutes` (B), that **Evaluation period** (C) reads `15 minutes` with `(1 aggregated points)` and that **Number of violations** is `1`. The last two are greyed out because they follow from the granularity.

  Choosing the granularity also sets **Frequency of evaluation** to the same value, which is why item 15 comes after item 11. If you see the frequency back on `15 minutes`, set it to `5 minutes` again.

  The aggregation granularity is the window of data the rule looks at each time it runs, 5 minutes by default, and the frequency of evaluation is how often it runs ([Create or edit a log search alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-log-alert-rule)). This rule runs every 5 minutes over the last 15, so one odd sample can't trigger it. Free disk space changes slowly, so a few minutes of delay don't matter. The number of violations is how many violating windows inside the evaluation period fire the alert, and one is enough here.

  The measure `Table rows` counts the rows the query returns, which suits events such as Windows event logs and Syslog. The threshold is the `where FreePct < 10` line, so any row is a violation, and a threshold value of `0` means more than zero rows.

  17. Select **Next: Actions**. If the **Select action groups** pane doesn't open by itself, select **Select action groups**.
  18. Tick `ag-labuser${NNN}` (the group from step 24) and select **Select**.

  Verify that the group is listed, then select **Next: Details**.

  ![The Details tab with Severity 2 - Warning (A), the rule name (B) and the description (C)](images/159-disk-details.png)

  19. On **Details**, open **Severity** (A) and select `2 - Warning`.
  20. Type `alert-disk-low-labuser${NNN}` in **Alert rule name** (B) and `A lab VM disk has less than 10 percent free space` in **Alert rule description** (C).
  21. Open **Advanced options**. **Automatically resolve alerts** is unticked, so the rule is stateless and fires on every run that finds a low disk ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)). **Mute actions** sets a wait before the actions fire again after an alert ([Create or edit a log search alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-log-alert-rule)). Leave both.
  22. Select **Next: Tags**, type the tag `LabUser` = `${LabUserXXX}` and select **Next: Review + create**.

  ![The Review + create tab with Create (A)](images/160-disk-review.png)

  23. On **Review + create**, check the scope, the condition, the action group and the details, and select **Create** (A). The review shows the threshold value blank. The saved rule holds `0`.

  Verify that the notification reads **Alert rule created** and that the portal returns to **Monitor** > **Alerts**.

  ![The Alert rules list with alert-disk-low-labuser001 and the other rules (A)](images/161-disk-rules-list.png)

  24. Select **Alert rules** in the toolbar.

  Verify that **Monitor** > **Alerts** > **Alert rules** lists `alert-disk-low-labuser${NNN}` (A), with the signal type `Log search` and the status `Enabled`.

  No disk here is close to full, so this rule stays quiet. To see it fire, create a second rule the same way with `where FreePct < 80`. The `C:` drive of the SQL VM has about 74 percent free, so it matches. In our test the alert fired about 2 minutes 37 seconds after the rule was created. Delete the copy afterwards.

  > **Would you like to know more?** [Create or edit a log search alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-log-alert-rule)

---

- [ ] 26. Alert when CPU goes over 90 percent

  A metric alert checks a number that Azure measures for the resource. Here that's the `Percentage CPU` host metric from step 7, which needs no agent. Create this rule from the VM's own **Alerts** page, so the VM is the only resource in the scope.

  ![The Condition tab with the message This metric isn't supported for the selected scope (A) and a warning box (B)](images/148-cpu-multivm-rejected.png)

  If you start from **Monitor** > **Alerts** and put more than one VM in the scope, the wizard refuses the signal `Percentage CPU` with `This metric isn't supported for the selected scope` (A) and a warning box (B), and a resource group scope has no metric signals at all. The platform accepts such a rule, so you create the one for the web VMs with the CLI at the end of this step.

  ![The Alerts page of sql001bmm1979 with Create (A) and Alert rule (B)](images/149-cpu-create-from-vm.png)

  1. In the search box at the top of the portal, type `Virtual machines`, select **Virtual machines** under **Services**, and select `sql${NNN}${suffix}`.
  2. In the left menu, under **Monitoring**, select **Alerts**.
  3. Select **Create** (A) > **Alert rule** (B). The wizard opens on the **Condition** tab, and the scope is already the VM.

  ![The Condition tab: the signal Percentage CPU (A), Static, Average and Greater than (B), the threshold 90 (C), Check every 1 minute and Lookback period 5 minutes (D)](images/150-cpu-condition.png)

  4. Open the **Signal name** list and choose `Percentage CPU` (marked `Recommended by Azure`). The portal sets the condition automatically from popular settings for this metric.
  5. Set **Threshold** (C) to `90`. The default is `80`. Leave the rest of the condition as it is.

  Verify that the preview reads `Whenever the average Percentage CPU is greater than 90%` and shows a dashed line at 90 percent.

  The condition is `Static`, `Average` and `Greater than`: Azure averages the metric over the lookback and compares the result with a fixed number. The lab uses 90 where the portal suggests 80. **Check every** is how often Azure evaluates the rule, and **Lookback period** is how far back each check looks, so this rule averages the last 5 minutes once a minute ([Create or edit a metric alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-metric-alert-rule)). `Dynamic` thresholds use machine learning to learn the metric's behavior and calculate the threshold, and they replace the fixed number with a **Threshold Sensitivity**. `Percentage CPU` has no dimensions to split by, so the tab has no **Split by dimensions** section.

  6. Select **Next: Actions**. If the **Select action groups** pane doesn't open by itself, select **Select action groups**.
  7. Tick `ag-labuser${NNN}` and select **Select**.

  Verify that the group is listed with `1 Email`, then select **Next: Details**.

  ![The Details tab: Severity 2 - Warning (A), the rule name alert-cpu-90-labuser001 (B) and the description (C)](images/152-cpu-details.png)

  8. On **Details**, open **Severity** (A) and select `2 - Warning`. The default is `3 - Informational`.
  9. Type `alert-cpu-90-labuser${NNN}` in **Alert rule name** (B) and `CPU above 90 percent on a lab VM` in **Alert rule description** (C).

  In **Advanced options**, **Enable upon creation** and **Automatically resolve alerts** are both ticked by default. With automatic resolve on, the alert is stateful: it's marked resolved once the condition isn't met for three consecutive checks ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)).

  10. Select **Next: Tags**, type the tag `LabUser` = `${LabUserXXX}` and select **Next: Review + create**.

  ![The Review + create tab with the condition values (A), the action group (B) and Create (C)](images/153-cpu-review.png)

  11. Check the review (A, B) and select **Create** (C).

  Verify that the notification reads **Alert rule created**. The portal returns to the VM's **Alerts** page, and the rule appears under **Monitor** > **Alerts** > **Alert rules**.

  The two web VMs need a second rule, `alert-cpu-90-web-labuser${NNN}`. One metric alert rule can monitor several resources of the same type in the same region and alerts on each one separately ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)). The CLI accepts the scope that the wizard refused. `--target-resource-type` and `--target-resource-region` tell Azure the rule covers several resources, and `--condition`, `--window-size` and `--evaluation-frequency` set the same average, 90 percent, 5-minute lookback and 1-minute check as the portal rule. Run the commands in **PowerShell 7** on your lab desktop.

  12. Sign in with the Azure CLI. A sign-in prompt opens: sign in as `${LabUserXXX}@msftlabs.org`.

  ```powershell
  az login
  ```

  13. Run the commands below. The first lines hold your values, the next five build the resource group name, the subscription ID and the resource IDs from them, and the last line creates the rule.

  ```powershell
  # replace with your values
  $LabUserXXX = 'LabUser001'
  $NNN        = '001'
  $suffix     = 'bmm1979'

  $rg  = "LAB-${LabUserXXX}"
  $sub = az account show --query id -o tsv
  $z1  = "/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.Compute/virtualMachines/web${NNN}${suffix}z1"
  $z2  = "/subscriptions/$sub/resourceGroups/$rg/providers/Microsoft.Compute/virtualMachines/web${NNN}${suffix}z2"
  $ag  = "/subscriptions/$sub/resourceGroups/$rg/providers/microsoft.insights/actionGroups/ag-labuser${NNN}"
  az monitor metrics alert create -g $rg -n "alert-cpu-90-web-labuser${NNN}" --scopes $z1 $z2 --condition "avg Percentage CPU > 90" --window-size 5m --evaluation-frequency 1m --severity 2 --target-resource-type Microsoft.Compute/virtualMachines --target-resource-region centralus --action $ag --description "CPU above 90 percent on a web VM" --tags "LabUser=${LabUserXXX}"
  ```

  Verify that the command returns the rule with `severity` `2` and two entries under `scopes`, and that **Monitor** > **Alerts** > **Alert rules** lists `alert-cpu-90-web-labuser${NNN}`. The rule is evaluated for each VM separately, and an alert fires for each one.

  > **Would you like to know more?** [Create or edit a metric alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-metric-alert-rule)

---

- [ ] 27. Alert when a web VM is powered off

  An activity log alert fires when Azure records an event in the activity log (step 9) that matches the rule, such as a VM being deallocated ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)). A VM that's off sends no data of its own, so the signal has to come from the platform.

  ![The Select a resource pane with web001bmm1979z1 (A) and web001bmm1979z2 (B) ticked, the two web VMs in the Selected resources list (C) and Apply (D)](images/134-va-scope-picker.png)

  1. Open **Monitor** > **Alerts** > **Create** > **Alert rule**. The **Select a resource** pane opens by itself for the scope.
  2. In the search box `Search to filter items...`, type `web${NNN}${suffix}`. The list shrinks to the web VMs and their disks, network interfaces and rules.
  3. Tick `web${NNN}${suffix}z1` (A) and `web${NNN}${suffix}z2` (B). Leave `sql${NNN}${suffix}` unticked, because this rule is about the web tier. A blue note says `Metric and Log signals might not be available if the scope includes multiple resources.`
  4. Check the **Selected resources** list (C): `2 virtual machines`.
  5. Select **Apply** (D), then **Next: Condition**.

  Verify that the two web VMs are the only resources on the **Scope** tab.

  ![The Select a signal pane with Deallocate typed in the search box (A) and the signal Deallocate Virtual Machine (Virtual Machines) (B)](images/136-va-signal-search.png)

  6. On **Condition**, select **See all signals** under **Signal name**. With this scope the pane lists only `Resource health (1)` and `Activity log (39)` ([Create or edit an activity log, service health, or resource health alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-activity-log-alert-rule)).
  7. In the search box (A), type `Deallocate`. The result is `Deallocate Virtual Machine (Virtual Machines)` with the source `Administrative` (B).
  8. Select the row and **Apply**. The wizard accepts one signal per rule.

  ![The Condition tab: the signal name (A), Event Level (B), Status (C) and Next: Actions (D)](images/138-va-condition.png)

  9. Check that the preview reads `Whenever the Activity Log has an event with Category='Administrative', Signal name='Deallocate Virtual Machine (Virtual Machines)'`.
  10. Leave **Event Level** (B) and **Event initiated by** as they are, so the rule matches a deallocate at any level and by anyone, including the automation that stops the lab VMs.
  11. Open **Status** (C) and untick **Failed** and **Started**. Keep `Succeeded`.

  Verify that **Status** shows only `Succeeded`.

  A stop writes a `Started` and a `Succeeded` event, and the rule fires for every event that matches. With all three statuses ticked, each stop gave three alerts in our test: two in the same minute and one about five minutes later. LAB06's agent treats every alert as a separate firing, so fewer alerts mean fewer investigations.

  12. Select **Next: Actions** (D).

  The rule matches `Deallocate Virtual Machine`. A deallocated VM has released its hardware, while a stopped VM is still allocated on a host ([States and billing status of Azure Virtual Machines](https://learn.microsoft.com/en-us/azure/virtual-machines/states-billing)). The portal's **Stop** button deallocates the VM, and so did the automation that stopped the lab VMs earlier. A stop from inside the operating system, or a **Power Off** operation, is a different signal, `Power Off Virtual Machine`, and this rule doesn't match it. Matching it needs a second rule.

  ![The Actions tab with ag-labuser001, 1 Email, in the list (A) and Next: Details (B)](images/142-va-actions-selected.png)

  13. On **Actions**, the **Select action groups** pane opens by itself. If it doesn't, select **Select action groups**. Tick `ag-labuser${NNN}` and select **Select**.

  Verify that the group is listed (A) with `1 Email` and select **Next: Details** (B).

  ![The Details tab: the rule name (A), the description (B) and Next: Tags (C)](images/143-va-details.png)

  14. On **Details**, type `alert-web-vm-off-labuser${NNN}` in **Alert rule name** (A).
  15. Type `A web VM was powered off or deallocated` in **Alert rule description** (B).

  An activity log alert has no **Severity** field. The **Alert rules** list shows these rules as `4 - Verbose`, which matters in LAB06, where the agent's response plan filters on severity.

  16. Select **Next: Tags** (C), type the tag `LabUser` = `${LabUserXXX}` and select **Next: Review + create**.

  ![The Review + create tab: the two web VMs (A), the condition (B), the action group (C), the rule name (D) and Create (E)](images/145-va-review-create.png)

  17. Check the review (A to D) and select **Create** (E).

  ![The Alert rules list with alert-web-vm-off-labuser001 (A), its target scope (B) and Status Enabled (C)](images/147-va-alert-rules-list.png)

  18. Select **Alert rules** in the toolbar of **Monitor** > **Alerts**.

  Verify that the notification reads **Alert rule created** and that **Alert rules** lists `alert-web-vm-off-labuser${NNN}` (A) with both VMs as its target scope (B), the signal type `Activity log` and the status `Enabled` (C).

  Activity log alerts are always stateless: the rule fires every time a matching event is recorded, so each deallocate raises its own alert and the alert condition stays `fired` ([What are Azure Monitor alerts?](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-overview)).

  > **Would you like to know more?** [Create or edit an activity log, service health, or resource health alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-activity-log-alert-rule)

---

- [ ] 28. Alert when the SQL Server service stops

  This log search alert reads the Windows service events you collect in step 13. Create it the way you created the disk alert in step 25, with different values.

  1. Open **Monitor** > **Alerts** > **Create** > **Alert rule**.
  2. On **Scope**, expand your resource group `LAB-${LabUserXXX}` in the **Select a resource** pane, tick the workspace `law-labuser${NNN}-${suffix}`, select **Apply** and then **Next: Condition**.
  3. On **Condition**, open **Signal name** and choose `Custom log search`. In the **Logs** pane, switch to **KQL mode** if the editor opens in **Simple mode**, and paste the query:

  ```kql
  Event
  | where EventLog == 'System' and EventID == 7036
  | where RenderedDescription has 'SQL Server (MSSQLSERVER)' and RenderedDescription has 'stopped state'
  ```

  4. Select **Run**, then **Continue Editing Alert**.
  5. Set **Threshold value** to `0` and **Frequency of evaluation** to `1 minute`. Leave the measurement and the rest of the alert logic as they are.

  ![The Condition tab of alert-sqlservice-labuser001 with the KQL (A) and the measurement Table rows, Count, 5 minutes (B)](images/162-sql-alert-condition.png)

  ![The Alert logic: Static, Greater than, threshold 0 (A) and Frequency of evaluation 1 minute (B)](images/164-sql-alert-logic.png)

  6. Select **Next: Actions**, tick `ag-labuser${NNN}` in the **Select action groups** pane and select **Select**.
  7. Select **Next: Details**.

  ![The Details tab of alert-sqlservice-labuser001 with Severity 1 - Error (A), the name (B) and the region (C)](images/163-sql-alert-details.png)

  8. Open **Severity** (A) and select `1 - Error`.
  9. Type `alert-sqlservice-labuser${NNN}` in **Alert rule name** (B) and `The SQL Server service on sql${NNN}${suffix} stopped` in **Alert rule description**.
  10. Select **Next: Tags**, type the tag `LabUser` = `${LabUserXXX}` and select **Next: Review + create**.
  11. Check the review and select **Create**.

  Verify that the notification reads **Alert rule created** and that **Monitor** > **Alerts** > **Alert rules** lists `alert-sqlservice-labuser${NNN}` with the signal type `Log search`.

  The query has no `summarize`, so the rule counts matching events with the measure `Table rows`: more than zero in the last 5 minutes, the default aggregation granularity, is a violation. It runs every minute, the shortest frequency the portal allows, so a stopped database raises an alert quickly. One minute needs a table that already holds data ([Create or edit a log search alert rule](https://learn.microsoft.com/en-us/azure/azure-monitor/alerts/alerts-create-log-alert-rule)), and `Event` does, thanks to the Windows rule from step 13.

  The System log writes event 7036 each time any service changes state, with the text `The <service> service entered the stopped state` or `...running state`, so the query narrows it down. For the database engine the text reads `The SQL Server (MSSQLSERVER) service entered the stopped state.` The SQL Server Agent service writes its own message, `The SQL Server Agent (MSSQLSERVER) service entered the stopped state.`, which the `has 'SQL Server (MSSQLSERVER)'` filter doesn't match. Stopping the database service stops the agent first, because it depends on it, so you get both messages and only the database one raises the alert.

  The rule reads the event log instead of the Windows Services setting of Change Tracking (step 18) because Change Tracking polls its service list on an interval, while the event is recorded at the moment the service changes state.

---

- [ ] 29. Make the SQL alert fire

  Stopping the SQL Server service takes the store down, because it reads its catalog from this database (LAB04). You stop it here to fire the alert and start it again at the end.

  1. Connect to `sql${NNN}${suffix}` with Bastion over RDP, the way you did in LAB03.
  2. In the remote session, open **PowerShell** as administrator and stop the database service:

  ```powershell
  Stop-Service MSSQLSERVER -Force
  ```

  `-Force` stops the SQL Server Agent service first.

  3. Wait. In our test the event reached the workspace about 27 seconds after the stop, and the alert fired about 131 seconds after the stop.
  4. In the portal, open **Monitor** > **Alerts**. The list shows the alerts of the last 24 hours that are `Fired`.

  Verify that a `Sev1` alert from `alert-sqlservice-labuser${NNN}` appears.

  5. Verify it in the workspace as well. Open `law-labuser${NNN}-${suffix}` > **Logs**, replace the text in the editor with this query, and select **Run**:

  ```kql
  Event
  | where TimeGenerated > ago(30m) and EventID == 7036
  | where RenderedDescription has 'SQL Server (MSSQLSERVER)'
  | project TimeGenerated, RenderedDescription
  | order by TimeGenerated desc
  ```

  Verify that the result lists the `stopped state` message of the SQL Server service.

  6. Back in the PowerShell window on the SQL VM, start the services again:

  ```powershell
  Start-Service MSSQLSERVER
  Start-Service SQLSERVERAGENT
  ```

  Verify that the same query now also lists the `running state` message. In LAB06 you let the agent do the restart.

---

## Check your work

The resource group now also holds `dcr-windows-labuser${NNN}`, `dcr-linux-labuser${NNN}`, the Change Tracking rule `ct-dcr-...`, `dash-labuser${NNN}-vm-health`, `ag-labuser${NNN}` and the five `alert-...` rules. LAB06 uses the action group and the alert rules.

[Lab guides](../LabGuides.md) | [Previous: LAB04 - Web tier: load balancer and two Ubuntu VMs](../LAB04/lab04.md) | [Next: LAB06 - Azure SRE Agent: investigate and recover](../LAB06/lab06.md)

<!--
PROMPT (owner, kept verbatim):

> PROMPT: 5. Lab05: Observability in Azure
>
> - Show how to use ResourceGraph (KQL)
> - How how to find Telemetry
> - Show to build Azure Monitor Agents (Extension)
> - Azure DCRs for Windows and Linux Telemetry to LAW + Change Tracking
> - Azure Monitor Grafana Dashboards from info in LAW
> - Azure Alerts
>   - Hard Drive Low Space
>   - CPU over 90%
>   - VM Powered Off (webApp)
>   - SQLService Not Running
-->
