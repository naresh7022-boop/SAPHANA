sap.ui.define(["sap/ui/model/json/JSONModel", "sap/ui/model/BindingMode", "sap/ui/Device"], function (JSONModel, BindingMode, Device) {
	"use strict";

	return {
		createDeviceModel: function () {
			const oModel = new JSONModel(Device);
			oModel.setDefaultBindingMode(BindingMode.OneWay);
			return oModel;
		},

		createLotModel: function () {
			return new JSONModel({
				loaded: false,
				ok: false,
				inspectionLot: "",
				plant: "",
				plantName: "",
				material: "",
				materialDesc: "",
				batch: "",
				supplierBatch: "",
				storageLocation: "",
				inspLotOrigin: "",
				inspLotOrigText: "",
				inspectionType: "",
				status: "SAMPLE PICKED",
				isUdClosed: false,
				mfgDate: "",
				expiryDate: "",
				totalPackages: 0,
				requiredSamples: 0,
				scannedSamples: 0,
				samplePickedBy: "NARESH",
				samplePickedName: "Naresh (Logged-in User)",
				sampleReceivedBy: "NARESH",
				sampleReceivedName: "Naresh (Logged-in User)",
				packages: [],
				chemists: [],
				dataSource: ""
			});
		},

		createViewModel: function () {
			return new JSONModel({
				lotInput: "",
				scanInput: "",
				busy: false,
				summaryExpanded: true,
				manualOverrideAuthorized: false,
				canSave: false,
				bannerVisible: false,
				bannerType: "Information",
				bannerText: "",
				zplPayload: "",
				labelPackageNo: ""
			});
		}
	};
});
