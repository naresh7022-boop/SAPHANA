/* global QUnit */
sap.ui.define(
	[
		"com/genesis/qcsample/controller/Main.controller",
		"com/genesis/qcsample/model/SampleService",
		"com/genesis/qcsample/model/formatter"
	],
	function (MainController, SampleService, formatter) {
		"use strict";

		QUnit.module("QC Sample Collection Unit Tests");

		QUnit.test("MainController exposes RF barcode & lot handlers", function (assert) {
			assert.strictEqual(typeof MainController.prototype.onLoadInspectionLot, "function");
			assert.strictEqual(typeof MainController.prototype.onBarcodeSubmit, "function");
			assert.strictEqual(typeof MainController.prototype.onSaveSampleCollection, "function");
			assert.strictEqual(typeof MainController.prototype.onReset, "function");
		});

		QUnit.test("calculateRequiredSamples enforces CEIL(sqrt(N)) + 1 capped at N", function (assert) {
			assert.strictEqual(SampleService.calculateRequiredSamples(0), 0);
			assert.strictEqual(SampleService.calculateRequiredSamples(1), 1);
			assert.strictEqual(SampleService.calculateRequiredSamples(2), 2);
			assert.strictEqual(SampleService.calculateRequiredSamples(3), 3);
			assert.strictEqual(SampleService.calculateRequiredSamples(4), 3);
			assert.strictEqual(SampleService.calculateRequiredSamples(9), 4);
			assert.strictEqual(SampleService.calculateRequiredSamples(10), 5);
			assert.strictEqual(SampleService.calculateRequiredSamples(25), 6);
		});

		QUnit.test("stripLeadingZeros normalizes SAP 20-char SU/HU and 12-char Lot numbers", function (assert) {
			assert.strictEqual(SampleService.stripLeadingZeros("00000000001000060241"), "1000060241");
			assert.strictEqual(SampleService.stripLeadingZeros("010000005780"), "10000005780");
			assert.strictEqual(SampleService.stripLeadingZeros("  1000060242  "), "1000060242");
			assert.strictEqual(SampleService.stripLeadingZeros(""), "");
		});

		QUnit.test("formatter formats SAP dates and live progress indicator", function (assert) {
			assert.strictEqual(formatter.formatSapDate("20261208"), "08.12.2026");
			assert.strictEqual(formatter.formatSapDate("00000000"), "-");
			assert.strictEqual(formatter.formatLiveCounter(1, 2, 2), "Scanned: 1 / Required: 2 (Total Packages: 2)");
			assert.strictEqual(formatter.formatProgressPercent(1, 2), 50);
		});
	}
);
