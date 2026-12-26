sap.ui.define(function () {
	"use strict";

	return {
		/**
		 * Formats SAP ABAP DATS string (YYYYMMDD) to DD.MM.YYYY.
		 * @param {string} sDats Raw SAP date string
		 * @returns {string} Formatted date or '-'
		 */
		formatSapDate: function (sDats) {
			if (!sDats || sDats === "00000000") {
				return "-";
			}
			const sClean = String(sDats).replace(/-/g, "").trim();
			if (sClean.length !== 8) {
				return sDats;
			}
			return `${sClean.slice(6, 8)}.${sClean.slice(4, 6)}.${sClean.slice(0, 4)}`;
		},

		/**
		 * Maps lot status code to SAPUI5 ValueState.
		 * @param {string} sStatus Lot status
		 * @param {boolean} bUdClosed Whether UD/Release already happened
		 * @returns {string} ValueState
		 */
		formatLotStatusState: function (sStatus, bUdClosed) {
			if (bUdClosed || sStatus === "RELEASED") {
				return "Success";
			}
			if (sStatus === "SAMPLE PICKED") {
				return "Information";
			}
			if (sStatus === "NO_STOCK" || sStatus === "NOT_FOUND") {
				return "Error";
			}
			return "Warning";
		},

		/**
		 * Computes progress bar percentage from scanned vs required count.
		 * @param {number} iScanned Scanned samples
		 * @param {number} iRequired Required samples
		 * @returns {number} 0..100
		 */
		formatProgressPercent: function (iScanned, iRequired) {
			if (!iRequired || iRequired <= 0) {
				return 0;
			}
			return Math.min(100, Math.round((iScanned / iRequired) * 100));
		},

		/**
		 * Computes ValueState for progress indicator & scanned KPI.
		 * @param {number} iScanned Scanned samples
		 * @param {number} iRequired Required samples
		 * @returns {string} ValueState
		 */
		formatProgressState: function (iScanned, iRequired) {
			if (!iRequired || iRequired <= 0) {
				return "None";
			}
			return iScanned >= iRequired ? "Success" : "Warning";
		},

		/**
		 * Formats live progress string: "Scanned: X / Required: Y (Total Packages: N)".
		 * @param {number} iScanned Scanned count
		 * @param {number} iRequired Required count
		 * @param {number} iTotal Total packages N
		 * @returns {string} Formatted progress text
		 */
		formatLiveCounter: function (iScanned, iRequired, iTotal) {
			return `Scanned: ${iScanned || 0} / Required: ${iRequired || 0} (Total Packages: ${iTotal || 0})`;
		},

		/**
		 * Formats boolean sampled flag to icon source.
		 * @param {boolean} bSampled Sampled flag
		 * @returns {string} SAP icon URI
		 */
		formatSampleIcon: function (bSampled) {
			return bSampled ? "sap-icon://accept" : "sap-icon://circle-task";
		},

		/**
		 * Formats boolean sampled flag to icon color.
		 * @param {boolean} bSampled Sampled flag
		 * @returns {string} CSS color or semantic token
		 */
		formatSampleIconColor: function (bSampled) {
			return bSampled ? "Positive" : "Neutral";
		}
	};
});
