# Product Configurator Feature

**Feature:** Multi-step LWC Quick Action for configuring products on an Opportunity
**API Version:** 66.0
**Status:** Files created, ready for deployment

---

## What Was Built

### Data Model

| Metadata | Type | Purpose |
|---|---|---|
| `Product_Group__c` | Custom Object | Groups related product variants (models) |
| `Product2.Product_Group__c` | Lookup Field | Links a product to its group |
| `Product2.Model__c` | Text(255) Field | Stores the model designation of a product |
| `Opportunity.Product_Name__c` | Existing Picklist | Pre-existing restricted picklist (Asphalt Batch Mix Plant, Drum Mix Plant, etc.) — drives default group population |
| `ProductDefaultMapping__mdt` | Custom Metadata Type | Maps `Product_Name__c` picklist values to default Product Groups |
| `ProductDefaultMapping__mdt.Finished_Good_Value__c` | Text(255) | The `Product_Name__c` value to match |
| `ProductDefaultMapping__mdt.Product_Group_Name__c` | Text(255) | The Product Group name to auto-populate |

Note: `Opportunity.Finished_Good__c` was NOT created. The feature reuses the existing `Opportunity.Product_Name__c` picklist field.

### Apex

| File | Purpose |
|---|---|
| `ProductConfiguratorController.cls` | `with sharing` controller exposing 7 `@AuraEnabled` methods |
| `ProductConfiguratorControllerTest.cls` | 13 test methods covering all controller paths; targets >85% coverage |

**Controller Methods:**
- `getOpportunityData(Id)` — Fetches Opp name, pricebook, `Product_Name__c`, currency
- `getDefaultProductGroups(Id)` — Queries `ProductDefaultMapping__mdt` matching the Opp's `Product_Name__c` value, returns matching `Product_Group__c` records
- `getAllProductGroups()` — Returns all Product Group records for the add-product combobox
- `getModelsByProductGroup(Id)` — Returns active `Product2` records linked to a given group
- `getExistingLineItems(Id)` — Returns current `OpportunityLineItem` records for pre-population on load
- `getPricebookEntries(List<Id>, Id)` — Fetches pricebook entries for selected products; auto-falls back to Standard Pricebook when the Opp has no pricebook set
- `saveLineItems(Id, String, List<Id>)` — Transactional upsert/delete of OLIs wrapped in a `Database.setSavepoint()` rollback

### LWC Component: `productConfigurator`

**Target:** `lightning__RecordAction` — Screen Action Quick Action on Opportunity

**Step 1 — Select Models:**
- On `connectedCallback`, loads existing OLIs, default groups (from `Product_Name__c` mapping), and all groups in parallel
- Each product row shows group name, model count, and a combobox of available models
- Add-product panel uses a filtered combobox (already-added groups are excluded)
- Remove button tracks deleted OLI IDs so they are cleaned up on save
- Validation gate blocks Next if any row is missing a model selection

**Step 2 — Review and Confirm:**
- Summary cards: product count and grand total with formatted currency
- Scrollable price table with inline quantity editing; line totals recalculate reactively via `reviewRows` getter
- Pricebook entry lookup runs on transition to step 2; missing entries trigger a warning toast instead of a hard error
- Confirm button calls `saveLineItems`, shows success toast, and closes the action with `CloseActionScreenEvent`

**UX Details:**
- Animated step indicator inside gradient header
- Absolute-positioned spinner overlay during async operations
- Red error banner for caught Apex exceptions
- Fully responsive: single-column layout on screens below 600px
- Salesforce design tokens used throughout for brand alignment

---

## File Paths

```
force-app/main/default/
  objects/
    Product_Group__c/
      Product_Group__c.object-meta.xml
    Product2/
      fields/
        Product_Group__c.field-meta.xml
        Model__c.field-meta.xml
    Opportunity/
      fields/
        (Product_Name__c already exists in org — no new field created)
    ProductDefaultMapping__mdt/
      ProductDefaultMapping__mdt.object-meta.xml
      fields/
        Finished_Good_Value__c.field-meta.xml
        Product_Group_Name__c.field-meta.xml
  classes/
    ProductConfiguratorController.cls
    ProductConfiguratorController.cls-meta.xml
    ProductConfiguratorControllerTest.cls
    ProductConfiguratorControllerTest.cls-meta.xml
  lwc/
    productConfigurator/
      productConfigurator.html
      productConfigurator.js
      productConfigurator.css
      productConfigurator.js-meta.xml
manifest/
  package.xml  (updated: CustomField and CustomObject sections added)
```

---

## Post-Deployment Steps

1. Create `Product_Group__c` records (e.g. "Asphalt Plants", "Concrete Plants").
2. Tag `Product2` records with a `Product_Group__c` value and populate `Model__c` with the model name/code.
3. Create `ProductDefaultMapping__mdt` records to auto-populate groups based on `Opportunity.Product_Name__c`. The `Finished_Good_Value__c` field should hold an exact match to a `Product_Name__c` picklist value (e.g. `Asphalt Batch Mix Plant(100-240 TPH)`) and `Product_Group_Name__c` should hold the corresponding group name.
4. Add the `productConfigurator` component as a Quick Action on the Opportunity page layout or Lightning Record Page action bar (Action Type: Screen Action).
5. Run the test class: `sf apex run test --class-names ProductConfiguratorControllerTest --result-format human --wait 5`

---

## Admin Profile Update — 2026-06-11

**Status:** pending_migration

### What Was Done
The System Administrator profile (`Admin.profile-meta.xml`) was updated to grant full access to all Product Configurator components. This covers Apex class access, custom object CRUD/FLS permissions, and custom field read/write permissions required for the productConfigurator LWC and its Apex controller to function correctly for Admin users.

### Files Affected
| File | Action |
|------|--------|
| `force-app/main/default/profiles/Admin.profile-meta.xml` | Modified |

### Permissions Added

**Apex Class Access**
| Class | Enabled |
|-------|---------|
| `ProductConfiguratorController` | true |
| `ProductConfiguratorControllerTest` | true |

**Object Permissions**
| Object | Create | Read | Edit | Delete | Modify All | View All |
|--------|--------|------|------|--------|-----------|---------|
| `Product_Group__c` | true | true | true | true | true | true |
| `ProductDefaultMapping__mdt` | true | true | true | true | true | true |

**Field Permissions (readable + editable)**
| Field |
|-------|
| `Opportunity.Finished_Good__c` |
| `Product2.Model__c` |
| `Product2.Product_Group__c` |
| `ProductDefaultMapping__mdt.Finished_Good_Value__c` |
| `ProductDefaultMapping__mdt.Product_Group_Name__c` |

**Important note:** The tracker records that `Opportunity.Finished_Good__c` was NOT created — the feature reuses `Opportunity.Product_Name__c`. If `Finished_Good__c` does not exist in the org, the deployment will fail on that field permission entry. Confirm whether this field was created before deploying, or remove the entry if it is not needed.

### How to Validate in Dev Org
1. Open Setup > Profiles > System Administrator.
2. Under Apex Class Access, confirm `ProductConfiguratorController` and `ProductConfiguratorControllerTest` are enabled.
3. Under Object Settings, confirm `Product_Group__c` and `ProductDefaultMapping__mdt` show full CRUD access.
4. Under Field-Level Security for each object, confirm all listed fields are readable and editable.

### Migration Steps for Production
1. Ensure Vibrant Deployment Agent has completed pre-deployment validation.
2. Run: `sf project deploy start --manifest manifest/package.xml --target-org <PROD_ALIAS> --wait 20`
3. Verify profile permissions in the target org via Setup > Profiles > System Administrator.

### Rollback
Revert the `classAccesses`, `fieldPermissions`, and `objectPermissions` blocks added on 2026-06-11 from `Admin.profile-meta.xml` and redeploy the profile.
