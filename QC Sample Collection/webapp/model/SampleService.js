sap.ui.define(function () {
	"use strict";

	/**
	 * Demo / offline fallback records modeled directly on SAP DS4/220
	 * tables (QALS, T001W, TQ31T, MATDOC/LTAP/LQUA/VEKP, ZPP_T_002, ZPP_T_003, ZQM_T_005).
	 */
	const MOCK_CHEMISTS = [
		{ id: "NARESH", name: "Naresh (Logged-in User)" },
		{ id: "VSREDDY", name: "yaddula Vijay Shekar Reddy" },
		{ id: "VRREDDY", name: "Vinay Reddy" },
		{ id: "SANDHLE", name: "Shriram Andhale" },
		{ id: "SSINGH", name: "SANJAY KUMAR" },
		{ id: "SHAHNAVAZ KO", name: "Shahnavaz Kola" }
	];

	const MOCK_LOTS = {
		"10000005780": {
			ok: true,
			errorCode: "",
			errorMessage: "",
			inspectionLot: "10000005780",
			plant: "1120",
			plantName: "Genesis",
			material: "8000009753",
			materialDesc: 'Apple Macbook Pro 14", M5',
			batch: "MBP-2026-01",
			supplierBatch: "SUP-APPLE-M5",
			storageLocation: "RM01",
			inspLotOrigin: "01",
			inspLotOrigText: "Goods Receipt",
			inspectionType: "01",
			status: "SAMPLE PICKED",
			isUdClosed: false,
			mfgDate: "20261208",
			expiryDate: "20281208",
			totalPackages: 2,
			requiredSamples: 2,
			scannedSamples: 0,
			samplePickedBy: "NARESH",
			samplePickedName: "Naresh (Logged-in User)",
			sampleReceivedBy: "NARESH",
			sampleReceivedName: "Naresh (Logged-in User)",
			packages: [
				{ itemNo: "1", packageNo: "1000060241", rawPackageNo: "00000000001000060241", packageType: "SU", quantity: "1.000", uom: "NOS", isSampled: false },
				{ itemNo: "2", packageNo: "1000060242", rawPackageNo: "00000000001000060242", packageType: "SU", quantity: "1.000", uom: "NOS", isSampled: false }
			],
			chemists: MOCK_CHEMISTS
		},
		"10000000087": {
			ok: true,
			errorCode: "",
			errorMessage: "",
			inspectionLot: "10000000087",
			plant: "1120",
			plantName: "Genesis",
			material: "1000000029",
			materialDesc: "3-Pentanone",
			batch: "IN25000024",
			supplierBatch: "SB_400000016",
			storageLocation: "CS01",
			inspLotOrigin: "01",
			inspLotOrigText: "Goods Receipt",
			inspectionType: "01",
			status: "SAMPLE PICKED",
			isUdClosed: false,
			mfgDate: "20250604",
			expiryDate: "20260604",
			totalPackages: 10,
			requiredSamples: 5,
			scannedSamples: 0,
			samplePickedBy: "NARESH",
			samplePickedName: "Naresh (Logged-in User)",
			sampleReceivedBy: "NARESH",
			sampleReceivedName: "Naresh (Logged-in User)",
			packages: Array.from({ length: 10 }, function (_, iIdx) {
				const sNum = String(1000057770 + iIdx + 1);
				return {
					itemNo: String(iIdx + 1),
					packageNo: sNum,
					rawPackageNo: sNum.padStart(20, "0"),
					packageType: "SU",
					quantity: "240.000",
					uom: "KG",
					isSampled: false
				};
			}),
			chemists: MOCK_CHEMISTS
		},
		"10000000008": {
			ok: true,
			errorCode: "UD_CLOSED",
			errorMessage: "Inspection Lot 10000000008 is already released / Usage Decision made.",
			inspectionLot: "10000000008",
			plant: "1120",
			plantName: "Genesis",
			material: "1000000029",
			materialDesc: "3-Pentanone",
			batch: "IN25000003",
			supplierBatch: "ART12",
			storageLocation: "CS01",
			inspLotOrigin: "01",
			inspLotOrigText: "Goods Receipt",
			inspectionType: "01",
			status: "RELEASED",
			isUdClosed: true,
			mfgDate: "20250420",
			expiryDate: "20280218",
			totalPackages: 4,
			requiredSamples: 3,
			scannedSamples: 3,
			samplePickedBy: "VSREDDY",
			samplePickedName: "yaddula Vijay Shekar Reddy",
			sampleReceivedBy: "VRREDDY",
			sampleReceivedName: "Vinay Reddy",
			packages: [
				{ itemNo: "1", packageNo: "1000000236", rawPackageNo: "00000000001000000236", packageType: "SU", quantity: "250.000", uom: "KG", isSampled: true },
				{ itemNo: "2", packageNo: "1000000237", rawPackageNo: "00000000001000000237", packageType: "SU", quantity: "250.000", uom: "KG", isSampled: true },
				{ itemNo: "3", packageNo: "1000000238", rawPackageNo: "00000000001000000238", packageType: "SU", quantity: "250.000", uom: "KG", isSampled: true },
				{ itemNo: "4", packageNo: "1000000239", rawPackageNo: "00000000001000000239", packageType: "SU", quantity: "250.000", uom: "KG", isSampled: false }
			],
			chemists: MOCK_CHEMISTS
		},
		"4000000007": {
			ok: true,
			errorCode: "",
			errorMessage: "",
			inspectionLot: "4000000007",
			plant: "1130",
			plantName: "Genesis Formulation",
			material: "4000000002",
			materialDesc: "HEEP",
			batch: "HE1P250001",
			supplierBatch: "",
			storageLocation: "HU01",
			inspLotOrigin: "04",
			inspLotOrigText: "Goods Receipt from Production",
			inspectionType: "04",
			status: "SAMPLE PICKED",
			isUdClosed: false,
			mfgDate: "20250522",
			expiryDate: "20250722",
			totalPackages: 5,
			requiredSamples: 4,
			scannedSamples: 0,
			samplePickedBy: "NARESH",
			samplePickedName: "Naresh (Logged-in User)",
			sampleReceivedBy: "NARESH",
			sampleReceivedName: "Naresh (Logged-in User)",
			packages: Array.from({ length: 5 }, function (_, iIdx) {
				const sHu = String(2000005220 + iIdx);
				return {
					itemNo: String(iIdx + 1),
					packageNo: sHu,
					rawPackageNo: sHu.padStart(20, "0"),
					packageType: "HU",
					quantity: "25.000",
					uom: "KG",
					isSampled: false
				};
			}),
			chemists: MOCK_CHEMISTS
		},
		"10000009991": {
			ok: false,
			errorCode: "NO_STOCK",
			errorMessage: "No WM/HU stock posted yet for Inspection Lot 10000009991.",
			inspectionLot: "10000009991",
			plant: "1120",
			plantName: "Genesis",
			material: "8000009753",
			materialDesc: 'Apple Macbook Pro 14", M5',
			batch: "",
			supplierBatch: "",
			storageLocation: "",
			inspLotOrigin: "01",
			inspLotOrigText: "Goods Receipt",
			inspectionType: "01",
			status: "NO_STOCK",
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
			chemists: MOCK_CHEMISTS
		}
	};

	/**
	 * Strips leading zeros from lot or SU/HU barcodes.
	 * @param {string} sValue Raw barcode
	 * @returns {string} Normalized value
	 */
	function stripLeadingZeros(sValue) {
		const sTrimmed = String(sValue || "").trim();
		if (!sTrimmed) {
			return "";
		}
		const sStripped = sTrimmed.replace(/^0+/, "");
		return sStripped || "0";
	}

	/**
	 * Enforces Required Samples = min(N, ceil(sqrt(N)) + 1).
	 * @param {number} iTotal Total packages N
	 * @returns {number} Required samples
	 */
	function calculateRequiredSamples(iTotal) {
		if (!iTotal || iTotal <= 0) {
			return 0;
		}
		const iCalc = Math.ceil(Math.sqrt(iTotal)) + 1;
		return Math.min(iTotal, iCalc);
	}

	/**
	 * Deep-clones mock payload and computes derived totals.
	 * @param {object} oSource Lot payload
	 * @returns {object} Cloned lot payload
	 */
	function normalizePayload(oSource) {
		const oCopy = JSON.parse(JSON.stringify(oSource));
		const aPackages = Array.isArray(oCopy.packages) ? oCopy.packages : [];
		oCopy.totalPackages = aPackages.length;
		oCopy.requiredSamples = calculateRequiredSamples(oCopy.totalPackages);
		oCopy.scannedSamples = aPackages.filter(function (oPkg) {
			return Boolean(oPkg.isSampled);
		}).length;
		return oCopy;
	}

	return {
		stripLeadingZeros: stripLeadingZeros,
		calculateRequiredSamples: calculateRequiredSamples,

		/**
		 * Loads an Inspection Lot from SAP ICF endpoint (/sap/bc/zqc_sample_rf)
		 * backed by ZCL_ZPP_P_ILS_RF (reusing ZPP_P_ILS logic), with automatic
		 * fallback to local DS4/220 sample dataset when running standalone via ui5 serve.
		 * @param {string} sLot Inspection Lot number
		 * @returns {Promise<object>} Normalized lot payload
		 */
		loadInspectionLot: function (sLot) {
			const sCleanLot = stripLeadingZeros(sLot);
			const sUrl = `/sap/bc/zqc_sample_rf?lot=${encodeURIComponent(sCleanLot)}`;

			return fetch(sUrl, {
				method: "GET",
				headers: { Accept: "application/json" }
			})
				.then(function (oResponse) {
					const sContentType = oResponse.headers.get("content-type") || "";
					if (!oResponse.ok || !sContentType.includes("application/json")) {
						throw new Error("BACKEND_UNAVAILABLE");
					}
					return oResponse.json();
				})
				.then(function (oData) {
					oData.dataSource = "SAP S/4HANA (ZPP_P_ILS_RF)";
					return normalizePayload(oData);
				})
				.catch(function () {
					const oMock = MOCK_LOTS[sCleanLot];
					if (!oMock) {
						return {
							ok: false,
							errorCode: "NOT_FOUND",
							errorMessage: `Inspection Lot ${sCleanLot} does not exist.`,
							inspectionLot: sCleanLot,
							totalPackages: 0,
							requiredSamples: 0,
							scannedSamples: 0,
							packages: [],
							chemists: MOCK_CHEMISTS,
							dataSource: "Local Preview (DS4/220 Mock)"
						};
					}
					const oNormalized = normalizePayload(oMock);
					oNormalized.dataSource = "Local Preview (DS4/220 Mock)";
					return oNormalized;
				});
		},

		/**
		 * Persists sample collection to SAP (/sap/bc/zqc_sample_rf?action=save)
		 * or updates local mock state in preview mode.
		 * @param {object} oPayload Lot payload to save
		 * @returns {Promise<object>} Save result
		 */
		saveSampleCollection: function (oPayload) {
			const aSelected = (oPayload.packages || [])
				.filter(function (oPkg) {
					return Boolean(oPkg.isSampled);
				})
				.map(function (oPkg) {
					return oPkg.packageNo;
				});

			const oBody = {
				lot: oPayload.inspectionLot,
				status: oPayload.status,
				pickedBy: oPayload.samplePickedBy,
				pickedName: oPayload.samplePickedName,
				receivedBy: oPayload.sampleReceivedBy,
				receivedName: oPayload.sampleReceivedName,
				packages: aSelected
			};

			return fetch("/sap/bc/zqc_sample_rf?action=save", {
				method: "POST",
				headers: {
					"Content-Type": "application/json",
					Accept: "application/json"
				},
				body: JSON.stringify(oBody)
			})
				.then(function (oResponse) {
					const sContentType = oResponse.headers.get("content-type") || "";
					if (!oResponse.ok || !sContentType.includes("application/json")) {
						throw new Error("BACKEND_UNAVAILABLE");
					}
					return oResponse.json();
				})
				.catch(function () {
					if (MOCK_LOTS[oPayload.inspectionLot]) {
						MOCK_LOTS[oPayload.inspectionLot] = JSON.parse(JSON.stringify(oPayload));
						if (oPayload.status === "RELEASED") {
							MOCK_LOTS[oPayload.inspectionLot].isUdClosed = true;
						}
					}
					return {
						ok: true,
						errorCode: "",
						errorMessage: `Sample collection posted (${aSelected.length} / ${oPayload.requiredSamples}) for Inspection Lot ${oPayload.inspectionLot}.`,
						status: oPayload.status,
						isUdClosed: oPayload.status === "RELEASED"
					};
				});
		}
	};
});
