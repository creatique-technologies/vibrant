import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';

import getOpportunityData from '@salesforce/apex/ProductConfiguratorController.getOpportunityData';
import getDefaultProductGroups from '@salesforce/apex/ProductConfiguratorController.getDefaultProductGroups';
import searchProductGroups from '@salesforce/apex/ProductConfiguratorController.searchProductGroups';
import getModelsByProductGroup from '@salesforce/apex/ProductConfiguratorController.getModelsByProductGroup';
import getExistingLineItems from '@salesforce/apex/ProductConfiguratorController.getExistingLineItems';
import getPricebookEntries from '@salesforce/apex/ProductConfiguratorController.getPricebookEntries';
import saveLineItems from '@salesforce/apex/ProductConfiguratorController.saveLineItems';

export default class ProductConfigurator extends LightningElement {
    @api recordId;

    @track currentStep = 1;
    @track productRows = [];
    @track isLoading = false;
    @track error = null;
    @track currencyCode = 'USD';
    @track showValidationHint = false;
    @track searchTerm = '';
    @track searchResults = [];
    @track showSearchDropdown = false;
    @track isSearching = false;

    _rowCounter = 0;
    _deletedLineItemIds = [];
    _searchTimer = null;

    // ─── Getters ──────────────────────────────────────────────────────────────

    get isStep1() { return this.currentStep === 1; }
    get isStep2() { return this.currentStep === 2; }
    get hasProducts() { return this.productRows.length > 0; }
    get productCount() { return this.productRows.length; }

    get defaultProductRows() { return this.productRows.filter(r => r.isDefault); }
    get additionalProductRows() { return this.productRows.filter(r => !r.isDefault); }
    get hasDefaultProducts() { return this.defaultProductRows.length > 0; }
    get hasAdditionalProducts() { return this.additionalProductRows.length > 0; }
    get defaultCount() { return this.defaultProductRows.length; }
    get additionalCount() { return this.additionalProductRows.length; }

    get isNextDisabled() {
        return this.productRows.length === 0 || this.productRows.some(r => !r.selectedModelId);
    }

    get filteredSearchResults() {
        const addedIds = new Set(this.productRows.map(r => r.groupId));
        return this.searchResults.filter(g => !addedIds.has(g.Id));
    }
    get hasSearchResults() { return this.filteredSearchResults.length > 0; }
    get showNoResults() {
        return this.searchTerm.trim().length >= 2 && !this.isSearching && this.searchResults.length === 0;
    }
    get showAllAdded() {
        return (
            this.searchTerm.trim().length >= 2 &&
            !this.isSearching &&
            this.searchResults.length > 0 &&
            this.filteredSearchResults.length === 0
        );
    }

    get reviewRows() {
        return this.productRows.map(r => ({
            ...r,
            lineTotal: (r.quantity || 1) * (r.unitPrice || 0)
        }));
    }
    get grandTotal() {
        return this.reviewRows.reduce((sum, r) => sum + r.lineTotal, 0);
    }

    get step1ContainerClass() { return 'step-item' + (this.currentStep >= 1 ? ' active' : ''); }
    get step2ContainerClass() { return 'step-item' + (this.currentStep >= 2 ? ' active' : ''); }
    get step1CircleClass() { return 'step-circle' + (this.currentStep >= 1 ? ' active' : ''); }
    get step2CircleClass() { return 'step-circle' + (this.currentStep >= 2 ? ' active' : ''); }
    get step1LabelClass() { return 'step-label' + (this.currentStep >= 1 ? ' active' : ''); }
    get step2LabelClass() { return 'step-label' + (this.currentStep >= 2 ? ' active' : ''); }

    // ─── Lifecycle ────────────────────────────────────────────────────────────

    async connectedCallback() {
        try {
            this.isLoading = true;
            this.error = null;

            const [oppData, existingOLIs, defaultGroups] = await Promise.all([
                getOpportunityData({ opportunityId: this.recordId }),
                getExistingLineItems({ opportunityId: this.recordId }),
                getDefaultProductGroups({ opportunityId: this.recordId })
            ]);

            this.currencyCode = oppData.currencyCode || 'USD';

            const defaultGroupIds = new Set(defaultGroups.map(g => g.Id));
            const groupsInOLIs = new Set();

            for (const oli of existingOLIs) {
                const groupId = oli.Product2.Product_Group__c;
                if (!groupId) continue;
                groupsInOLIs.add(groupId);
                // eslint-disable-next-line no-await-in-loop
                const models = await getModelsByProductGroup({ productGroupId: groupId });
                this.productRows.push(this._buildRow({
                    groupId,
                    groupName: oli.Product2.Product_Group__r ? oli.Product2.Product_Group__r.Name : oli.Product2.Name,
                    models,
                    selectedModelId: oli.Product2Id,
                    selectedModelName: oli.Product2.Model__c || oli.Product2.Name,
                    existingLineItemId: oli.Id,
                    pricebookEntryId: oli.PricebookEntryId,
                    unitPrice: oli.UnitPrice,
                    quantity: oli.Quantity,
                    isDefault: defaultGroupIds.has(groupId)
                }));
            }

            for (const group of defaultGroups) {
                if (!groupsInOLIs.has(group.Id)) {
                    // eslint-disable-next-line no-await-in-loop
                    const models = await getModelsByProductGroup({ productGroupId: group.Id });
                    this.productRows.push(this._buildRow({
                        groupId: group.Id,
                        groupName: group.Name,
                        models,
                        selectedModelId: null,
                        selectedModelName: null,
                        existingLineItemId: null,
                        pricebookEntryId: null,
                        unitPrice: null,
                        quantity: 1,
                        isDefault: true
                    }));
                }
            }
        } catch (err) {
            this._handleError(err);
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Search Handlers ──────────────────────────────────────────────────────

    handleSearchInput(event) {
        const val = event.detail.value || '';
        this.searchTerm = val;

        if (this._searchTimer) {
            clearTimeout(this._searchTimer);
        }

        if (val.trim().length < 2) {
            this.searchResults = [];
            this.showSearchDropdown = false;
            this.isSearching = false;
            return;
        }

        this.showSearchDropdown = true;
        this.isSearching = true;

        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._searchTimer = setTimeout(() => {
            this._doSearch(val);
        }, 300);
    }

    async _doSearch(term) {
        try {
            const results = await searchProductGroups({ searchTerm: term });
            if (this.searchTerm === term) {
                this.searchResults = results || [];
            }
        } catch (err) {
            this.searchResults = [];
            this._handleError(err);
        } finally {
            this.isSearching = false;
        }
    }

    handleSearchFocus() {
        if (this.searchTerm.trim().length >= 2 && this.searchResults.length > 0) {
            this.showSearchDropdown = true;
        }
    }

    handleSearchBlur() {
        // Delay so onmousedown on a result item fires before dropdown closes
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        setTimeout(() => {
            this.showSearchDropdown = false;
        }, 200);
    }

    async handleSearchResultClick(event) {
        const groupId = event.currentTarget.dataset.id;
        const groupName = event.currentTarget.dataset.name;

        if (this.productRows.some(r => r.groupId === groupId)) {
            this._showToast('Already Added', `"${groupName}" is already in the list.`, 'info');
            return;
        }

        try {
            this.isLoading = true;
            const models = await getModelsByProductGroup({ productGroupId: groupId });
            this.productRows = [
                ...this.productRows,
                this._buildRow({
                    groupId,
                    groupName,
                    models,
                    selectedModelId: null,
                    selectedModelName: null,
                    existingLineItemId: null,
                    pricebookEntryId: null,
                    unitPrice: null,
                    quantity: 1,
                    isDefault: false
                })
            ];
            this.searchTerm = '';
            this.searchResults = [];
            this.showSearchDropdown = false;
        } catch (err) {
            this._handleError(err);
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Step 1 Handlers ──────────────────────────────────────────────────────

    handleModelChange(event) {
        const rowId = event.target.dataset.id;
        const selectedProductId = event.detail.value;
        this.productRows = this.productRows.map(row => {
            if (row.id !== rowId) return row;
            const opt = row.modelOptions.find(o => o.value === selectedProductId);
            return { ...row, selectedModelId: selectedProductId, selectedModelName: opt ? opt.label : '' };
        });
        this.showValidationHint = false;
    }

    handleRemoveProduct(event) {
        const rowId = event.currentTarget.dataset.id;
        const row = this.productRows.find(r => r.id === rowId);
        if (row && row.existingLineItemId) {
            this._deletedLineItemIds.push(row.existingLineItemId);
        }
        this.productRows = this.productRows.filter(r => r.id !== rowId);
    }

    async handleNext() {
        if (this.productRows.some(r => !r.selectedModelId)) {
            this.showValidationHint = true;
            return;
        }
        try {
            this.isLoading = true;
            this.error = null;

            const productIds = this.productRows.map(r => r.selectedModelId);
            const pbeList = await getPricebookEntries({ productIds, opportunityId: this.recordId });

            const pbeMap = {};
            pbeList.forEach(pbe => { pbeMap[pbe.Product2Id] = pbe; });

            const missing = this.productRows.filter(r => !pbeMap[r.selectedModelId]);
            if (missing.length > 0) {
                const names = missing.map(r => r.selectedModelName || r.groupName).join(', ');
                this._showToast(
                    'Pricing Not Found',
                    `No active pricebook entry for: ${names}. Please add to an active pricebook.`,
                    'warning'
                );
                return;
            }

            this.productRows = this.productRows.map(row => {
                const pbe = pbeMap[row.selectedModelId];
                return {
                    ...row,
                    pricebookEntryId: pbe.Id,
                    unitPrice: pbe.UnitPrice,
                    selectedModelName: pbe.Product2.Model__c || pbe.Product2.Name
                };
            });

            this.currentStep = 2;
        } catch (err) {
            this._handleError(err);
        } finally {
            this.isLoading = false;
        }
    }

    // ─── Step 2 Handlers ──────────────────────────────────────────────────────

    handleBack() {
        this.currentStep = 1;
    }

    handleQuantityChange(event) {
        const rowId = event.target.dataset.id;
        const qty = Math.max(1, parseFloat(event.detail.value) || 1);
        this.productRows = this.productRows.map(row =>
            row.id === rowId ? { ...row, quantity: qty } : row
        );
    }

    async handleConfirm() {
        try {
            this.isLoading = true;
            this.error = null;

            const lineItems = this.productRows.map(row => ({
                id: row.existingLineItemId || null,
                pricebookEntryId: row.pricebookEntryId,
                quantity: row.quantity || 1,
                unitPrice: row.unitPrice
            }));

            await saveLineItems({
                opportunityId: this.recordId,
                lineItemsJson: JSON.stringify(lineItems),
                deletedLineItemIds: this._deletedLineItemIds
            });

            this._showToast('Success', 'Products configured and saved successfully!', 'success');
            this.dispatchEvent(new CloseActionScreenEvent());
        } catch (err) {
            this._handleError(err);
        } finally {
            this.isLoading = false;
        }
    }

    handleCancel() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }

    // ─── Private Helpers ──────────────────────────────────────────────────────

    _buildRow({
        groupId, groupName, models, selectedModelId, selectedModelName,
        existingLineItemId, pricebookEntryId, unitPrice, quantity, isDefault = false
    }) {
        const modelOptions = models.map(m => ({ label: m.Model__c || m.Name, value: m.Id }));
        return {
            id: `row-${++this._rowCounter}`,
            groupId,
            groupName,
            modelOptions,
            hasModels: modelOptions.length > 0,
            modelCount: modelOptions.length,
            selectedModelId,
            selectedModelName,
            existingLineItemId,
            pricebookEntryId,
            unitPrice,
            quantity: quantity || 1,
            isDefault,
            rowClass: `product-row ${isDefault ? 'product-row-default' : 'product-row-additional'}`,
            badgeClass: `product-badge ${isDefault ? 'product-badge-default' : 'product-badge-additional'}`,
            typeBadgeClass: isDefault ? 'type-badge type-badge-fg' : 'type-badge type-badge-comp',
            typeLabel: isDefault ? 'Finished Good' : 'Component'
        };
    }

    _showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    _handleError(err) {
        const msg = err.body && err.body.message ? err.body.message : err.message || 'An unexpected error occurred';
        this.error = msg;
        this._showToast('Error', msg, 'error');
        console.error('ProductConfigurator error:', err);
    }
}
