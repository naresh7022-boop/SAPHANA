sap.ui.define(function () {
	"use strict";

	return {
		name: "QUnit test suite for the UI5 Application: com.genesis.qcsample",
		defaults: {
			page: "ui5://test-resources/com/genesis/qcsample/Test.qunit.html?testsuite={suite}&test={name}",
			qunit: {
				version: 2
			},
			sinon: {
				version: 1
			},
			ui5: {
				language: "EN",
				theme: "sap_horizon"
			},
			coverage: {
				only: "com/genesis/qcsample/",
				never: "test-resources/com/genesis/qcsample/"
			},
			loader: {
				paths: {
					"com/genesis/qcsample": "../"
				}
			}
		},
		tests: {
			"unit/unitTests": {
				title: "Unit tests for com.genesis.qcsample"
			},
			"integration/opaTests": {
				title: "Integration tests for com.genesis.qcsample"
			}
		}
	};
});
