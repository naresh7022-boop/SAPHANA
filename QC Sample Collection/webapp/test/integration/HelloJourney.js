/* global QUnit */
sap.ui.define(["sap/ui/test/opaQunit", "./pages/Main"], function (opaTest) {
	"use strict";

	QUnit.module("QC Sample Collection RF Flow");

	opaTest("Should load lot 10000005780, enforce sqrt(N)+1 scanning, and enable Save", function (Given, When, Then) {
		Given.iStartMyUIComponent({
			componentConfig: {
				name: "com.genesis.qcsample"
			}
		});

		When.onTheMainPage.iEnterInspectionLot("10000005780");
		When.onTheMainPage.iPressLoadButton();

		Then.onTheMainPage.iShouldSeePackagesLoaded(2);
		Then.onTheMainPage.iShouldSeeProgressText("Scanned: 0 / Required: 2 (Total Packages: 2)");
		Then.onTheMainPage.iShouldSeeSaveButtonEnabled(false);

		// Valid scan 1 (with leading zeros to verify stripping)
		When.onTheMainPage.iScanBarcode("00000000001000060241");
		Then.onTheMainPage.iShouldSeeProgressText("Scanned: 1 / Required: 2 (Total Packages: 2)");
		Then.onTheMainPage.iShouldSeeSaveButtonEnabled(false);

		// Duplicate scan -> must not double count
		When.onTheMainPage.iScanBarcode("1000060241");
		Then.onTheMainPage.iShouldSeeProgressText("Scanned: 1 / Required: 2 (Total Packages: 2)");

		// Invalid scan -> must not count
		When.onTheMainPage.iScanBarcode("9999999999");
		Then.onTheMainPage.iShouldSeeProgressText("Scanned: 1 / Required: 2 (Total Packages: 2)");

		// Valid scan 2 -> meets required 2/2 -> Scan input disabled, Save enabled
		When.onTheMainPage.iScanBarcode("1000060242");
		Then.onTheMainPage.iShouldSeeProgressText("Scanned: 2 / Required: 2 (Total Packages: 2)");
		Then.onTheMainPage.iShouldSeeScanInputEnabled(false);
		Then.onTheMainPage.iShouldSeeSaveButtonEnabled(true);

		Then.iTeardownMyApp();
	});
});
