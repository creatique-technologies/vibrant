public with sharing class ProductConfiguratorController {

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> getOpportunityData(Id opportunityId) {
        try {
            Opportunity opp = [
                SELECT Id, Name, Pricebook2Id, Product_Name__c
                FROM Opportunity
                WHERE Id = :opportunityId
                LIMIT 1
            ];
            Map<String, Object> result = new Map<String, Object>();
            result.put('opportunity', opp);
            result.put('pricebookId', opp.Pricebook2Id);
            result.put('currencyCode', 'USD');
            return result;
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Product_Group__c> getDefaultProductGroups(Id opportunityId) {
        try {
            Opportunity opp = [
                SELECT Product_Name__c
                FROM Opportunity
                WHERE Id = :opportunityId
                LIMIT 1
            ];
            if (String.isBlank(opp.Product_Name__c)) {
                return new List<Product_Group__c>();
            }
            List<ProductDefaultMapping__mdt> mappings = [
                SELECT Product_Group_Name__c
                FROM ProductDefaultMapping__mdt
                WHERE Finished_Good_Value__c = :opp.Product_Name__c
            ];
            Set<String> groupNames = new Set<String>();
            for (ProductDefaultMapping__mdt m : mappings) {
                groupNames.add(m.Product_Group_Name__c);
            }
            if (groupNames.isEmpty()) {
                return new List<Product_Group__c>();
            }
            return [
                SELECT Id, Name
                FROM Product_Group__c
                WHERE Name IN :groupNames
                ORDER BY Name
            ];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Product_Group__c> getAllProductGroups() {
        try {
            return [SELECT Id, Name FROM Product_Group__c ORDER BY Name];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Product2> getModelsByProductGroup(Id productGroupId) {
        try {
            return [
                SELECT Id, Name, Model__c, ProductCode, Description
                FROM Product2
                WHERE Product_Group__c = :productGroupId
                AND IsActive = true
                ORDER BY Model__c, Name
            ];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<OpportunityLineItem> getExistingLineItems(Id opportunityId) {
        try {
            return [
                SELECT Id, Product2Id, Product2.Name, Product2.Model__c,
                       Product2.Product_Group__c, Product2.Product_Group__r.Name,
                       Quantity, UnitPrice, TotalPrice, PricebookEntryId
                FROM OpportunityLineItem
                WHERE OpportunityId = :opportunityId
                ORDER BY Product2.Name
            ];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<PricebookEntry> getPricebookEntries(List<Id> productIds, Id opportunityId) {
        try {
            Opportunity opp = [SELECT Pricebook2Id FROM Opportunity WHERE Id = :opportunityId LIMIT 1];
            Id pricebookId = opp.Pricebook2Id;
            if (pricebookId == null) {
                Pricebook2 stdPb = [SELECT Id FROM Pricebook2 WHERE IsStandard = true AND IsActive = true LIMIT 1];
                pricebookId = stdPb.Id;
            }
            return [
                SELECT Id, Product2Id, Product2.Name, Product2.Model__c,
                       Product2.Product_Group__r.Name, UnitPrice, Pricebook2Id,
                       IsActive
                FROM PricebookEntry
                WHERE Product2Id IN :productIds
                AND Pricebook2Id = :pricebookId
                AND IsActive = true
            ];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Product_Group__c> searchProductGroups(String searchTerm) {
        try {
            if (String.isBlank(searchTerm) || searchTerm.trim().length() < 2) {
                return new List<Product_Group__c>();
            }
            String likeQuery = '%' + String.escapeSingleQuotes(searchTerm.trim()) + '%';
            return [
                SELECT Id, Name
                FROM Product_Group__c
                WHERE Name LIKE :likeQuery
                ORDER BY Name
                LIMIT 10
            ];
        } catch (Exception e) {
            throw new AuraHandledException(e.getMessage());
        }
    }

    @AuraEnabled
    public static void saveLineItems(
        Id opportunityId,
        String lineItemsJson,
        List<Id> deletedLineItemIds
    ) {
        Savepoint sp = Database.setSavepoint();
        try {
            if (deletedLineItemIds != null && !deletedLineItemIds.isEmpty()) {
                List<OpportunityLineItem> toDelete = [
                    SELECT Id FROM OpportunityLineItem
                    WHERE Id IN :deletedLineItemIds
                    AND OpportunityId = :opportunityId
                ];
                if (!toDelete.isEmpty()) delete toDelete;
            }

            List<Object> rawItems = (List<Object>) JSON.deserializeUntyped(lineItemsJson);
            List<OpportunityLineItem> toUpsert = new List<OpportunityLineItem>();
            Id firstPbeId = null;

            for (Object rawItem : rawItems) {
                Map<String, Object> item = (Map<String, Object>) rawItem;
                OpportunityLineItem oli = new OpportunityLineItem();
                String existingId = (String) item.get('id');
                if (String.isNotBlank(existingId)) {
                    oli.Id = (Id) existingId;
                }
                oli.OpportunityId = opportunityId;
                oli.PricebookEntryId = (Id) item.get('pricebookEntryId');
                oli.Quantity = Decimal.valueOf(String.valueOf(item.get('quantity')));
                oli.UnitPrice = Decimal.valueOf(String.valueOf(item.get('unitPrice')));
                if (firstPbeId == null) firstPbeId = oli.PricebookEntryId;
                toUpsert.add(oli);
            }

            if (firstPbeId != null) {
                Opportunity opp = [SELECT Id, Pricebook2Id FROM Opportunity WHERE Id = :opportunityId FOR UPDATE];
                if (opp.Pricebook2Id == null) {
                    PricebookEntry pbe = [SELECT Pricebook2Id FROM PricebookEntry WHERE Id = :firstPbeId LIMIT 1];
                    opp.Pricebook2Id = pbe.Pricebook2Id;
                    update opp;
                }
            }

            if (!toUpsert.isEmpty()) upsert toUpsert;

        } catch (Exception e) {
            Database.rollback(sp);
            throw new AuraHandledException(e.getMessage());
        }
    }
}
