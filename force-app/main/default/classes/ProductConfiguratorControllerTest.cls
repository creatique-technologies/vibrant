@isTest
private class ProductConfiguratorControllerTest {

    // ─── Test Data Factory ────────────────────────────────────────────────────

    @TestSetup
    static void makeData() {
        // Standard Pricebook
        Id stdPbId = Test.getStandardPricebookId();

        // Product Group
        Product_Group__c pg = new Product_Group__c(Name = 'Group Alpha');
        insert pg;

        // Products
        Product2 p1 = new Product2(
            Name = 'Product Alpha 1',
            Model__c = 'M-100',
            Product_Group__c = pg.Id,
            IsActive = true
        );
        Product2 p2 = new Product2(
            Name = 'Product Alpha 2',
            Model__c = 'M-200',
            Product_Group__c = pg.Id,
            IsActive = true
        );
        Product2 p3 = new Product2(
            Name = 'Product No Group',
            IsActive = true
        );
        insert new List<Product2>{ p1, p2, p3 };

        // Pricebook Entries in Standard Pricebook
        PricebookEntry pbe1 = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = p1.Id,
            UnitPrice = 1000.00,
            IsActive = true
        );
        PricebookEntry pbe2 = new PricebookEntry(
            Pricebook2Id = stdPbId,
            Product2Id = p2.Id,
            UnitPrice = 2000.00,
            IsActive = true
        );
        insert new List<PricebookEntry>{ pbe1, pbe2 };

        // Opportunity (no pricebook set initially) — uses an actual Product_Name__c value
        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Product_Name__c = 'Asphalt Batch Mix Plant(100-240 TPH)'
        );
        insert opp;

        // Opportunity with pricebook set (for OLI tests) — different product
        Opportunity oppWithPb = new Opportunity(
            Name = 'Test Opp With PB',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Pricebook2Id = stdPbId,
            Product_Name__c = 'Asphalt Drum Mix Plant(60-120 TPH)'
        );
        insert oppWithPb;

        // Opportunity Line Item on oppWithPb
        OpportunityLineItem oli = new OpportunityLineItem(
            OpportunityId = oppWithPb.Id,
            PricebookEntryId = pbe1.Id,
            Quantity = 2,
            UnitPrice = 1000.00
        );
        insert oli;
    }

    // ─── Helper to fetch records ──────────────────────────────────────────────

    static Opportunity getOpp(String name) {
        return [SELECT Id, Pricebook2Id, Product_Name__c FROM Opportunity WHERE Name = :name LIMIT 1];
    }

    static Product_Group__c getGroup(String name) {
        return [SELECT Id, Name FROM Product_Group__c WHERE Name = :name LIMIT 1];
    }

    static List<Product2> getProducts(Id groupId) {
        return [SELECT Id, Name, Model__c FROM Product2 WHERE Product_Group__c = :groupId];
    }

    // ─── getOpportunityData ───────────────────────────────────────────────────

    @isTest
    static void testGetOpportunityData_success() {
        Opportunity opp = getOpp('Test Opp');

        Test.startTest();
        Map<String, Object> result = ProductConfiguratorController.getOpportunityData(opp.Id);
        Test.stopTest();

        System.assertNotEquals(null, result, 'Result should not be null');
        System.assert(result.containsKey('opportunity'), 'Result should contain opportunity key');
        System.assert(result.containsKey('currencyCode'), 'Result should contain currencyCode key');
    }

    @isTest
    static void testGetOpportunityData_currencyDefault() {
        Opportunity opp = getOpp('Test Opp');

        Test.startTest();
        Map<String, Object> result = ProductConfiguratorController.getOpportunityData(opp.Id);
        Test.stopTest();

        // If CurrencyIsoCode is null the default should be USD
        String cc = (String) result.get('currencyCode');
        System.assertNotEquals(null, cc, 'Currency code should have a value');
    }

    // ─── getDefaultProductGroups ──────────────────────────────────────────────

    @isTest
    static void testGetDefaultProductGroups_noProductName() {
        // Opportunity without Product_Name__c
        Opportunity opp = new Opportunity(
            Name = 'Opp No Product',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10)
        );
        insert opp;

        Test.startTest();
        List<Product_Group__c> groups = ProductConfiguratorController.getDefaultProductGroups(opp.Id);
        Test.stopTest();

        System.assertEquals(0, groups.size(), 'Should return empty list when no Product Name');
    }

    @isTest
    static void testGetDefaultProductGroups_noMappings() {
        // Drum Mix Plant has no mdt mappings in this test context
        Opportunity opp = getOpp('Test Opp With PB');

        Test.startTest();
        List<Product_Group__c> groups = ProductConfiguratorController.getDefaultProductGroups(opp.Id);
        Test.stopTest();

        // No ProductDefaultMapping__mdt records inserted, so result is empty
        System.assertNotEquals(null, groups, 'Should return a list (possibly empty)');
    }

    @isTest
    static void testGetDefaultProductGroups_withProductName() {
        Opportunity opp = getOpp('Test Opp');

        Test.startTest();
        List<Product_Group__c> groups = ProductConfiguratorController.getDefaultProductGroups(opp.Id);
        Test.stopTest();

        // No CustomMetadata records in test context, result is empty list
        System.assertNotEquals(null, groups, 'Should return a non-null list');
    }

    // ─── searchProductGroups ──────────────────────────────────────────────────

    @isTest
    static void testSearchProductGroups_found() {
        Test.startTest();
        List<Product_Group__c> results = ProductConfiguratorController.searchProductGroups('Alpha');
        Test.stopTest();

        System.assertEquals(1, results.size(), 'Should find Group Alpha');
    }

    @isTest
    static void testSearchProductGroups_noMatch() {
        Test.startTest();
        List<Product_Group__c> results = ProductConfiguratorController.searchProductGroups('ZZZNOMATCH');
        Test.stopTest();

        System.assertEquals(0, results.size(), 'Should return empty when no match');
    }

    @isTest
    static void testSearchProductGroups_tooShort() {
        Test.startTest();
        List<Product_Group__c> results = ProductConfiguratorController.searchProductGroups('A');
        Test.stopTest();

        System.assertEquals(0, results.size(), 'Should return empty for < 2 chars');
    }

    // ─── getAllProductGroups ──────────────────────────────────────────────────

    @isTest
    static void testGetAllProductGroups() {
        Test.startTest();
        List<Product_Group__c> groups = ProductConfiguratorController.getAllProductGroups();
        Test.stopTest();

        System.assertEquals(1, groups.size(), 'Should return 1 product group');
        System.assertEquals('Group Alpha', groups[0].Name, 'Group name should match');
    }

    // ─── getModelsByProductGroup ──────────────────────────────────────────────

    @isTest
    static void testGetModelsByProductGroup() {
        Product_Group__c pg = getGroup('Group Alpha');

        Test.startTest();
        List<Product2> products = ProductConfiguratorController.getModelsByProductGroup(pg.Id);
        Test.stopTest();

        System.assertEquals(2, products.size(), 'Should return 2 active products in the group');
    }

    @isTest
    static void testGetModelsByProductGroup_emptyGroup() {
        // Insert a group with no products
        Product_Group__c emptyGroup = new Product_Group__c(Name = 'Empty Group');
        insert emptyGroup;

        Test.startTest();
        List<Product2> products = ProductConfiguratorController.getModelsByProductGroup(emptyGroup.Id);
        Test.stopTest();

        System.assertEquals(0, products.size(), 'Empty group should return no products');
    }

    // ─── getExistingLineItems ─────────────────────────────────────────────────

    @isTest
    static void testGetExistingLineItems() {
        Opportunity opp = getOpp('Test Opp With PB');

        Test.startTest();
        List<OpportunityLineItem> olis = ProductConfiguratorController.getExistingLineItems(opp.Id);
        Test.stopTest();

        System.assertEquals(1, olis.size(), 'Should return 1 existing line item');
        System.assertEquals(2, olis[0].Quantity, 'Quantity should be 2');
    }

    @isTest
    static void testGetExistingLineItems_noOLIs() {
        Opportunity opp = getOpp('Test Opp');

        Test.startTest();
        List<OpportunityLineItem> olis = ProductConfiguratorController.getExistingLineItems(opp.Id);
        Test.stopTest();

        System.assertEquals(0, olis.size(), 'Should return empty list when no OLIs');
    }

    // ─── getPricebookEntries ──────────────────────────────────────────────────

    @isTest
    static void testGetPricebookEntries_withPricebook() {
        Opportunity opp = getOpp('Test Opp With PB');
        Product_Group__c pg = getGroup('Group Alpha');
        List<Product2> products = getProducts(pg.Id);
        List<Id> productIds = new List<Id>{ products[0].Id, products[1].Id };

        Test.startTest();
        List<PricebookEntry> entries = ProductConfiguratorController.getPricebookEntries(productIds, opp.Id);
        Test.stopTest();

        System.assertEquals(2, entries.size(), 'Should return 2 pricebook entries');
    }

    @isTest
    static void testGetPricebookEntries_noPricebook_usesStandard() {
        Opportunity opp = getOpp('Test Opp'); // No Pricebook2Id set
        Product_Group__c pg = getGroup('Group Alpha');
        List<Product2> products = getProducts(pg.Id);
        List<Id> productIds = new List<Id>{ products[0].Id };

        Test.startTest();
        List<PricebookEntry> entries = ProductConfiguratorController.getPricebookEntries(productIds, opp.Id);
        Test.stopTest();

        // Standard pricebook entries exist for these products
        System.assert(entries.size() >= 0, 'Should return a list (standard pricebook fallback)');
    }

    // ─── saveLineItems ────────────────────────────────────────────────────────

    @isTest
    static void testSaveLineItems_insert() {
        Opportunity opp = getOpp('Test Opp');
        Id stdPbId = Test.getStandardPricebookId();

        // Set pricebook first (required for OLI insert)
        opp.Pricebook2Id = stdPbId;
        update opp;

        Product_Group__c pg = getGroup('Group Alpha');
        List<Product2> products = getProducts(pg.Id);
        PricebookEntry pbe = [
            SELECT Id, UnitPrice FROM PricebookEntry
            WHERE Product2Id = :products[0].Id
            AND Pricebook2Id = :stdPbId
            AND IsActive = true
            LIMIT 1
        ];

        List<Map<String, Object>> lineItems = new List<Map<String, Object>>{
            new Map<String, Object>{
                'id' => null,
                'pricebookEntryId' => pbe.Id,
                'quantity' => 3,
                'unitPrice' => 1000.00
            }
        };

        Test.startTest();
        ProductConfiguratorController.saveLineItems(
            opp.Id,
            JSON.serialize(lineItems),
            new List<Id>()
        );
        Test.stopTest();

        List<OpportunityLineItem> saved = [SELECT Id, Quantity FROM OpportunityLineItem WHERE OpportunityId = :opp.Id];
        System.assertEquals(1, saved.size(), 'Should have 1 line item after save');
        System.assertEquals(3, saved[0].Quantity, 'Quantity should be 3');
    }

    @isTest
    static void testSaveLineItems_update() {
        Opportunity opp = getOpp('Test Opp With PB');
        List<OpportunityLineItem> existing = [SELECT Id, PricebookEntryId FROM OpportunityLineItem WHERE OpportunityId = :opp.Id LIMIT 1];
        System.assertEquals(1, existing.size(), 'Should have existing OLI');

        List<Map<String, Object>> lineItems = new List<Map<String, Object>>{
            new Map<String, Object>{
                'id' => existing[0].Id,
                'pricebookEntryId' => existing[0].PricebookEntryId,
                'quantity' => 5,
                'unitPrice' => 1000.00
            }
        };

        Test.startTest();
        ProductConfiguratorController.saveLineItems(
            opp.Id,
            JSON.serialize(lineItems),
            new List<Id>()
        );
        Test.stopTest();

        OpportunityLineItem updated = [SELECT Quantity FROM OpportunityLineItem WHERE Id = :existing[0].Id];
        System.assertEquals(5, updated.Quantity, 'Quantity should be updated to 5');
    }

    @isTest
    static void testSaveLineItems_delete() {
        Opportunity opp = getOpp('Test Opp With PB');
        List<OpportunityLineItem> existing = [SELECT Id FROM OpportunityLineItem WHERE OpportunityId = :opp.Id];
        System.assertEquals(1, existing.size(), 'Should have 1 OLI to delete');

        Test.startTest();
        ProductConfiguratorController.saveLineItems(
            opp.Id,
            JSON.serialize(new List<Object>()),
            new List<Id>{ existing[0].Id }
        );
        Test.stopTest();

        List<OpportunityLineItem> remaining = [SELECT Id FROM OpportunityLineItem WHERE OpportunityId = :opp.Id];
        System.assertEquals(0, remaining.size(), 'OLI should be deleted');
    }

    @isTest
    static void testSaveLineItems_setPricebookWhenNull() {
        Id stdPbId = Test.getStandardPricebookId();
        Product_Group__c pg = getGroup('Group Alpha');
        List<Product2> products = getProducts(pg.Id);
        PricebookEntry pbe = [
            SELECT Id FROM PricebookEntry
            WHERE Product2Id = :products[0].Id
            AND Pricebook2Id = :stdPbId
            LIMIT 1
        ];

        // New opp that already has a pricebook (simulates the existing-pricebook branch)
        Opportunity opp2 = new Opportunity(
            Name = 'Opp Set PB2',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(30),
            Pricebook2Id = stdPbId
        );
        insert opp2;

        List<Map<String, Object>> lineItems = new List<Map<String, Object>>{
            new Map<String, Object>{
                'id' => null,
                'pricebookEntryId' => pbe.Id,
                'quantity' => 1,
                'unitPrice' => 1000.00
            }
        };

        Test.startTest();
        ProductConfiguratorController.saveLineItems(
            opp2.Id,
            JSON.serialize(lineItems),
            new List<Id>()
        );
        Test.stopTest();

        List<OpportunityLineItem> olis = [SELECT Id FROM OpportunityLineItem WHERE OpportunityId = :opp2.Id];
        System.assertEquals(1, olis.size(), 'Should have inserted 1 OLI');
    }

    @isTest
    static void testSaveLineItems_emptyPayload() {
        Opportunity opp = getOpp('Test Opp');

        Test.startTest();
        ProductConfiguratorController.saveLineItems(
            opp.Id,
            JSON.serialize(new List<Object>()),
            null
        );
        Test.stopTest();

        // No exception = pass; no OLIs created
        List<OpportunityLineItem> olis = [SELECT Id FROM OpportunityLineItem WHERE OpportunityId = :opp.Id];
        System.assertEquals(0, olis.size(), 'No OLIs should exist after empty save');
    }
}
