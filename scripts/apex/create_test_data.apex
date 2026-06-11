List<Product_Group__c> groups = new List<Product_Group__c>{
    new Product_Group__c(Name = 'Asphalt Batch Mix Plant'),
    new Product_Group__c(Name = 'Asphalt Drum Mix Plant'),
    new Product_Group__c(Name = 'Concrete Batching Plant')
};
insert groups;

Map<String, Id> groupMap = new Map<String, Id>();
for (Product_Group__c g : groups) groupMap.put(g.Name, g.Id);

List<Product2> products = new List<Product2>{
    new Product2(Name='ABM-100 Asphalt Batch Mix Plant', ProductCode='ABM-100', Model__c='ABM-100', Product_Group__c=groupMap.get('Asphalt Batch Mix Plant'), IsActive=true, Description='100 TPH Asphalt Batch Mix Plant'),
    new Product2(Name='ABM-160 Asphalt Batch Mix Plant', ProductCode='ABM-160', Model__c='ABM-160', Product_Group__c=groupMap.get('Asphalt Batch Mix Plant'), IsActive=true, Description='160 TPH Asphalt Batch Mix Plant'),
    new Product2(Name='ABM-240 Asphalt Batch Mix Plant', ProductCode='ABM-240', Model__c='ABM-240', Product_Group__c=groupMap.get('Asphalt Batch Mix Plant'), IsActive=true, Description='240 TPH Asphalt Batch Mix Plant'),
    new Product2(Name='ADM-60 Asphalt Drum Mix Plant',   ProductCode='ADM-60',  Model__c='ADM-60',  Product_Group__c=groupMap.get('Asphalt Drum Mix Plant'),  IsActive=true, Description='60 TPH Asphalt Drum Mix Plant'),
    new Product2(Name='ADM-90 Asphalt Drum Mix Plant',   ProductCode='ADM-90',  Model__c='ADM-90',  Product_Group__c=groupMap.get('Asphalt Drum Mix Plant'),  IsActive=true, Description='90 TPH Asphalt Drum Mix Plant'),
    new Product2(Name='ADM-120 Asphalt Drum Mix Plant',  ProductCode='ADM-120', Model__c='ADM-120', Product_Group__c=groupMap.get('Asphalt Drum Mix Plant'),  IsActive=true, Description='120 TPH Asphalt Drum Mix Plant'),
    new Product2(Name='CBP-30 Concrete Batching Plant',  ProductCode='CBP-30',  Model__c='CBP-30',  Product_Group__c=groupMap.get('Concrete Batching Plant'), IsActive=true, Description='30 m3/hr Concrete Batching Plant'),
    new Product2(Name='CBP-60 Concrete Batching Plant',  ProductCode='CBP-60',  Model__c='CBP-60',  Product_Group__c=groupMap.get('Concrete Batching Plant'), IsActive=true, Description='60 m3/hr Concrete Batching Plant'),
    new Product2(Name='CBP-90 Concrete Batching Plant',  ProductCode='CBP-90',  Model__c='CBP-90',  Product_Group__c=groupMap.get('Concrete Batching Plant'), IsActive=true, Description='90 m3/hr Concrete Batching Plant')
};
insert products;

Id stdPbId = [SELECT Id FROM Pricebook2 WHERE IsStandard = true AND IsActive = true LIMIT 1].Id;

List<PricebookEntry> pbes = new List<PricebookEntry>{
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[0].Id, UnitPrice=4500000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[1].Id, UnitPrice=6500000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[2].Id, UnitPrice=8500000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[3].Id, UnitPrice=3200000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[4].Id, UnitPrice=4800000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[5].Id, UnitPrice=5800000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[6].Id, UnitPrice=2800000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[7].Id, UnitPrice=4200000, IsActive=true),
    new PricebookEntry(Pricebook2Id=stdPbId, Product2Id=products[8].Id, UnitPrice=6000000, IsActive=true)
};
insert pbes;

System.debug('SUCCESS: ' + groups.size() + ' Groups, ' + products.size() + ' Products, ' + pbes.size() + ' PBEs created');
