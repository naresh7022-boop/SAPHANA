sap.ui.define(
	["sap/ui/test/Opa5", "sap/ui/test/actions/Press", "sap/ui/test/actions/EnterText"],
	function (Opa5, Press, EnterText) {
		"use strict";

		const sViewName = "com.genesis.qcsample.view.Main";

		Opa5.createPageObjects({
			onTheMainPage: {
				actions: {
					iEnterInspectionLot: function (sLot) {
						return this.waitFor({
							id: "inspectionLotInput",
							viewName: sViewName,
							actions: new EnterText({ text: sLot, clearTextFirst: true }),
							errorMessage: "Could not find inspectionLotInput"
						});
					},

					iPressLoadButton: function () {
						return this.waitFor({
							id: "loadLotBtn",
							viewName: sViewName,
							actions: new Press(),
							errorMessage: "Could not find loadLotBtn"
						});
					},

					iScanBarcode: function (sBarcode) {
						return this.waitFor({
							id: "scanBarcodeInput",
							viewName: sViewName,
							actions: new EnterText({ text: sBarcode, clearTextFirst: true, pressEnterKey: true }),
							errorMessage: "Could not find scanBarcodeInput"
						});
					}
				},

				assertions: {
					iShouldSeePackagesLoaded: function (iExpectedCount) {
						return this.waitFor({
							id: "packagesTable",
							viewName: sViewName,
							check: function (oTable) {
								return oTable.getItems().length === iExpectedCount;
							},
							success: function () {
								Opa5.assert.ok(true, `Loaded ${iExpectedCount} packages`);
							},
							errorMessage: `Expected ${iExpectedCount} packages in table`
						});
					},

					iShouldSeeSaveButtonEnabled: function (bEnabled) {
						return this.waitFor({
							id: "saveBtn",
							viewName: sViewName,
							matchers: function (oButton) {
								return oButton.getEnabled() === bEnabled;
							},
							success: function () {
								Opa5.assert.ok(true, `Save button enabled=${bEnabled}`);
							},
							errorMessage: `Expected Save button enabled=${bEnabled}`
						});
					},

					iShouldSeeScanInputEnabled: function (bEnabled) {
						return this.waitFor({
							id: "scanBarcodeInput",
							viewName: sViewName,
							matchers: function (oInput) {
								return oInput.getEnabled() === bEnabled;
							},
							success: function () {
								Opa5.assert.ok(true, `Scan input enabled=${bEnabled}`);
							},
							errorMessage: `Expected scan input enabled=${bEnabled}`
						});
					},

					iShouldSeeProgressText: function (sExpected) {
						return this.waitFor({
							id: "sampleProgressIndicator",
							viewName: sViewName,
							check: function (oIndicator) {
								return oIndicator.getDisplayValue() === sExpected;
							},
							success: function () {
								Opa5.assert.ok(true, `Progress shows: ${sExpected}`);
							},
							errorMessage: `Expected progress text '${sExpected}'`
						});
					}
				}
			}
		});
	}
);
