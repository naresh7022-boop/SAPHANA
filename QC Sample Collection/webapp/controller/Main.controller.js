sap.ui.define(
	[
		"./BaseController",
		"sap/m/MessageToast",
		"sap/m/MessageBox",
		"sap/ui/core/Fragment",
		"../model/SampleService"
	],
	function (BaseController, MessageToast, MessageBox, Fragment, SampleService) {
		"use strict";

		return BaseController.extend("com.genesis.qcsample.controller.Main", {
			onInit: function () {
				this._oAudioCtx = null;
			},

			onAfterRendering: function () {
				const oScanInput = this.byId("scanBarcodeInput");
				if (oScanInput && !this._bScanDelegateAttached) {
					this._bScanDelegateAttached = true;
					// Support Honeywell CT70 DataWedge Tab suffix in addition to Enter
					oScanInput.addEventDelegate(
						{
							onsaptabnext: function (oEvent) {
								const sVal = this.getModel("view").getProperty("/scanInput");
								if (sVal && sVal.trim()) {
									oEvent.preventDefault();
									this.onBarcodeSubmit();
								}
							}
						},
						this
					);
				}

				const oLotModel = this.getModel("lot");
				if (oLotModel && oLotModel.getProperty("/loaded")) {
					this._focusScanInput();
				} else {
					this._focusControl("inspectionLotInput");
				}
			},

			/**
			 * Loads an Inspection Lot via SampleService (ZPP_P_ILS_RF / ZPP_P_ILS logic).
			 */
			onLoadInspectionLot: function () {
				const oViewModel = this.getModel("view");
				const oLotModel = this.getModel("lot");
				const sLotInput = SampleService.stripLeadingZeros(oViewModel.getProperty("/lotInput"));

				if (!sLotInput) {
					this._showBanner("Error", "Please enter or scan a valid Inspection Lot number.");
					this._playTone("error");
					this._focusControl("inspectionLotInput");
					return;
				}

				oViewModel.setProperty("/busy", true);
				oViewModel.setProperty("/bannerVisible", false);

				SampleService.loadInspectionLot(sLotInput)
					.then(
						function (oPayload) {
							oViewModel.setProperty("/busy", false);

							if (oPayload.errorCode === "NOT_FOUND") {
								oLotModel.setProperty("/loaded", false);
								this._showBanner("Error", oPayload.errorMessage);
								this._playTone("error");
								this._focusControl("inspectionLotInput");
								return;
							}

							oPayload.loaded = true;
							oLotModel.setData(oPayload);

							// Show required Inspection Lot details on screen above SU/HU Scan
							oViewModel.setProperty("/summaryExpanded", true);
							oViewModel.setProperty("/scanInput", "");
							this._refreshSaveState();

							if (oPayload.errorCode === "NO_STOCK") {
								this._showBanner("Warning", oPayload.errorMessage);
								this._playTone("warning");
							} else if (oPayload.isUdClosed) {
								this._showBanner("Information", oPayload.errorMessage || `Inspection Lot ${oPayload.inspectionLot} is already released / Usage Decision made.`);
							} else if (oPayload.requiredSamples > 0 && oPayload.scannedSamples >= oPayload.requiredSamples) {
								this._showBanner("Success", "Sample collection scan completed.");
								this._focusControl("saveBtn");
							} else {
								this._showBanner(
									"Information",
									`Lot ${oPayload.inspectionLot} loaded: ${oPayload.totalPackages} packages, ${oPayload.requiredSamples} samples required (√N + 1).`
								);
								this._focusScanInput();
							}
						}.bind(this)
					)
					.catch(
						function () {
							oViewModel.setProperty("/busy", false);
							this._showBanner("Error", "Unable to retrieve Inspection Lot data.");
							this._playTone("error");
						}.bind(this)
					);
			},

			onLotCameraScanSuccess: function (oEvent) {
				if (oEvent.getParameter("cancelled")) {
					return;
				}
				const sText = oEvent.getParameter("text");
				if (sText) {
					this.getModel("view").setProperty("/lotInput", sText.trim());
					this.onLoadInspectionLot();
				}
			},

			onPackageCameraScanSuccess: function (oEvent) {
				if (oEvent.getParameter("cancelled")) {
					return;
				}
				const sText = oEvent.getParameter("text");
				if (sText) {
					this.getModel("view").setProperty("/scanInput", sText.trim());
					this.onBarcodeSubmit();
				}
			},

			onCameraScanFail: function () {
				MessageToast.show("Camera barcode scan unavailable or failed. Use laser scanner or manual entry.");
				this._focusScanInput();
			},

			/**
			 * Validates scanned SU / HU barcode against fetched packages (strips leading zeros),
			 * marks valid rows in green Success state, detects duplicates & invalid barcodes,
			 * and triggers acoustic + haptic feedback.
			 */
			onBarcodeSubmit: function () {
				const oViewModel = this.getModel("view");
				const oLotModel = this.getModel("lot");
				const sRawScan = oViewModel.getProperty("/scanInput");
				const sCleanScan = SampleService.stripLeadingZeros(sRawScan);

				oViewModel.setProperty("/scanInput", "");

				if (!oLotModel.getProperty("/loaded")) {
					this._showBanner("Error", "Please load an Inspection Lot first.");
					this._playTone("error");
					this._focusControl("inspectionLotInput");
					return;
				}

				if (oLotModel.getProperty("/isUdClosed")) {
					this._showBanner("Warning", "Inspection Lot is already released / Usage Decision made. Scanning is locked.");
					this._playTone("warning");
					return;
				}

				const iRequiredBefore = oLotModel.getProperty("/requiredSamples") || 0;
				const iScannedBefore = oLotModel.getProperty("/scannedSamples") || 0;
				if (iRequiredBefore > 0 && iScannedBefore >= iRequiredBefore) {
					this._showBanner("Success", "Sample collection scan completed.");
					MessageToast.show("Sample collection scan completed.");
					this._focusControl("saveBtn");
					return;
				}

				if (!sCleanScan) {
					this._showBanner("Error", "Please scan or enter a valid SU / HU barcode.");
					this._playTone("error");
					this._focusScanInput();
					return;
				}

				const aPackages = oLotModel.getProperty("/packages") || [];
				const sLotNo = oLotModel.getProperty("/inspectionLot");
				const iMatchIdx = aPackages.findIndex(function (oPkg) {
					return (
						SampleService.stripLeadingZeros(oPkg.packageNo) === sCleanScan ||
						SampleService.stripLeadingZeros(oPkg.rawPackageNo) === sCleanScan
					);
				});

				if (iMatchIdx === -1) {
					this._playTone("error");
					this._vibrate([180, 60, 180]);
					this._showBanner("Error", `Invalid SU/HU! Does not belong to Inspection Lot ${sLotNo}.`);
					this._focusScanInput();
					return;
				}

				const oMatched = aPackages[iMatchIdx];
				if (oMatched.isSampled) {
					this._playTone("warning");
					this._vibrate([80, 50, 80]);
					this._showBanner("Warning", "SU/HU already scanned for sample.");
					MessageToast.show("SU/HU already scanned for sample.");
					this._focusScanInput();
					return;
				}

				// Valid scan -> tick row & highlight green
				oLotModel.setProperty(`/packages/${iMatchIdx}/isSampled`, true);
				this._recalculateCounts();
				this._playTone("success");
				this._vibrate(60);

				const iRequired = oLotModel.getProperty("/requiredSamples") || 0;
				const iScanned = oLotModel.getProperty("/scannedSamples") || 0;
				if (iRequired > 0 && iScanned >= iRequired) {
					MessageToast.show("Sample collection scan completed.");
					this._showBanner("Success", "Sample collection scan completed.");
					this._focusControl("saveBtn");
				} else {
					const sVerifiedMsg = `SU/HU ${oMatched.packageNo} verified and marked.`;
					MessageToast.show(sVerifiedMsg);
					this._showBanner("Success", sVerifiedMsg);
					this._focusScanInput();
				}
			},

			onManualSampleToggle: function () {
				this._recalculateCounts();
				const oLotModel = this.getModel("lot");
				const iRequired = oLotModel.getProperty("/requiredSamples") || 0;
				const iScanned = oLotModel.getProperty("/scannedSamples") || 0;
				if (iRequired > 0 && iScanned >= iRequired) {
					this._showBanner("Success", "Sample collection scan completed.");
					this._focusControl("saveBtn");
				} else {
					this._focusScanInput();
				}
			},

			onSaveSampleCollection: function () {
				const oLotModel = this.getModel("lot");
				const oViewModel = this.getModel("view");
				const oData = oLotModel.getData();

				if (oData.scannedSamples < oData.requiredSamples) {
					this._playTone("warning");
					MessageBox.warning(
						`Required ${oData.requiredSamples} samples (√N + 1), but only ${oData.scannedSamples} scanned.`
					);
					return;
				}

				oViewModel.setProperty("/busy", true);
				SampleService.saveSampleCollection(oData)
					.then(
						function (oResult) {
							oViewModel.setProperty("/busy", false);
							if (!oResult.ok) {
								this._playTone("error");
								this._showBanner("Error", oResult.errorMessage);
								return;
							}
							if (oResult.isUdClosed) {
								oLotModel.setProperty("/isUdClosed", true);
							}
							this._refreshSaveState();
							this._playTone("success");
							this._showBanner("Success", oResult.errorMessage);
							MessageToast.show(oResult.errorMessage);
						}.bind(this)
					)
					.catch(
						function () {
							oViewModel.setProperty("/busy", false);
							this._playTone("error");
							this._showBanner("Error", "Failed to save sample collection.");
						}.bind(this)
					);
			},

			onOpenChemistDialog: function () {
				const oView = this.getView();
				if (!this._pChemistDialog) {
					this._pChemistDialog = Fragment.load({
						id: oView.getId(),
						name: "com.genesis.qcsample.view.ChemistDialog",
						controller: this
					}).then(function (oDialog) {
						oView.addDependent(oDialog);
						return oDialog;
					});
				}
				this._pChemistDialog.then(function (oDialog) {
					oDialog.open();
				});
			},

			onChemistSelectionChange: function (oEvent) {
				const oItem = oEvent.getParameter("selectedItem");
				if (!oItem) {
					return;
				}
				const oCtx = oItem.getBindingContext("lot");
				if (!oCtx) {
					return;
				}
				const sName = oCtx.getProperty("name");
				const sId = oEvent.getSource().getId();
				const oLotModel = this.getModel("lot");
				if (sId.includes("pickedByCombo")) {
					oLotModel.setProperty("/samplePickedName", sName);
				} else if (sId.includes("receivedByCombo")) {
					oLotModel.setProperty("/sampleReceivedName", sName);
				}
			},

			onCloseChemistDialog: function () {
				this._pChemistDialog.then(
					function (oDialog) {
						oDialog.close();
						this._focusScanInput();
					}.bind(this)
				);
			},

			onOpenLabelPreview: function () {
				const oLot = this.getModel("lot").getData();
				const aSampled = (oLot.packages || []).filter(function (oPkg) {
					return Boolean(oPkg.isSampled);
				});
				const sPkgNo = aSampled.length ? aSampled[aSampled.length - 1].packageNo : "";
				const sZpl = [
					"^XA",
					"^FO30,20^A0N,28,28^FDQC SAMPLE LABEL^FS",
					`^FO30,55^A0N,22,22^FDLot: ${oLot.inspectionLot}  Plant: ${oLot.plant}^FS`,
					`^FO30,85^A0N,20,20^FDMat: ${oLot.material} - ${oLot.materialDesc}^FS`,
					`^FO30,115^A0N,20,20^FDBatch: ${oLot.batch || "-"}^FS`,
					`^FO30,145^A0N,22,22^FDSU/HU: ${sPkgNo}^FS`,
					`^FO30,175^BCN,60,Y,N,N^FD${sPkgNo}^FS`,
					`^FO30,255^A0N,18,18^FDSamples: ${oLot.scannedSamples}/${oLot.requiredSamples} (N=${oLot.totalPackages}) By:${oLot.samplePickedBy}^FS`,
					"^XZ"
				].join("\n");

				const oViewModel = this.getModel("view");
				oViewModel.setProperty("/labelPackageNo", sPkgNo);
				oViewModel.setProperty("/zplPayload", sZpl);

				const oView = this.getView();
				if (!this._pLabelDialog) {
					this._pLabelDialog = Fragment.load({
						id: oView.getId(),
						name: "com.genesis.qcsample.view.LabelPreviewDialog",
						controller: this
					}).then(function (oDialog) {
						oView.addDependent(oDialog);
						return oDialog;
					});
				}
				this._pLabelDialog.then(function (oDialog) {
					oDialog.open();
				});
			},

			onConfirmPrintLabel: function () {
				const sPkg = this.getModel("view").getProperty("/labelPackageNo");
				MessageToast.show(`Sample label queued for Zebra thermal printer (SU/HU ${sPkg}).`);
				this.onCloseLabelPreview();
			},

			onCloseLabelPreview: function () {
				this._pLabelDialog.then(
					function (oDialog) {
						oDialog.close();
						this._focusScanInput();
					}.bind(this)
				);
			},

			onReset: function () {
				const oLotModel = this.getModel("lot");
				const oViewModel = this.getModel("view");
				oLotModel.setData({
					loaded: false,
					ok: false,
					inspectionLot: "",
					totalPackages: 0,
					requiredSamples: 0,
					scannedSamples: 0,
					packages: []
				});
				oViewModel.setProperty("/lotInput", "");
				oViewModel.setProperty("/scanInput", "");
				oViewModel.setProperty("/summaryExpanded", true);
				oViewModel.setProperty("/canSave", false);
				oViewModel.setProperty("/bannerVisible", false);
				this._focusControl("inspectionLotInput");
			},

			onCloseBanner: function () {
				this.getModel("view").setProperty("/bannerVisible", false);
			},

			_recalculateCounts: function () {
				const oLotModel = this.getModel("lot");
				const aPackages = oLotModel.getProperty("/packages") || [];
				const iScanned = aPackages.filter(function (oPkg) {
					return Boolean(oPkg.isSampled);
				}).length;
				oLotModel.setProperty("/scannedSamples", iScanned);
				this._refreshSaveState();
			},

			_refreshSaveState: function () {
				const oLot = this.getModel("lot").getData();
				const bCanSave =
					Boolean(oLot.loaded) &&
					!oLot.isUdClosed &&
					oLot.requiredSamples > 0 &&
					oLot.scannedSamples >= oLot.requiredSamples;
				this.getModel("view").setProperty("/canSave", bCanSave);
			},

			_showBanner: function (sType, sText) {
				const oViewModel = this.getModel("view");
				oViewModel.setProperty("/bannerType", sType);
				oViewModel.setProperty("/bannerText", sText);
				oViewModel.setProperty("/bannerVisible", Boolean(sText));
			},

			_focusScanInput: function () {
				this._focusControl("scanBarcodeInput");
			},

			_focusControl: function (sId) {
				const oCtrl = this.byId(sId);
				if (oCtrl) {
					setTimeout(function () {
						oCtrl.focus();
					}, 80);
				}
			},

			_vibrate: function (vPattern) {
				if (typeof navigator !== "undefined" && typeof navigator.vibrate === "function") {
					navigator.vibrate(vPattern);
				}
			},

			_playTone: function (sKind) {
				try {
					const AudioCtx = window.AudioContext || window.webkitAudioContext;
					if (!AudioCtx) {
						return;
					}
					if (!this._oAudioCtx) {
						this._oAudioCtx = new AudioCtx();
					}
					const oCtx = this._oAudioCtx;
					const fnBeep = function (fFreq, fStartOffset, fDuration, sWave) {
						const oOsc = oCtx.createOscillator();
						const oGain = oCtx.createGain();
						oOsc.type = sWave;
						oOsc.frequency.setValueAtTime(fFreq, oCtx.currentTime + fStartOffset);
						oGain.gain.setValueAtTime(0.18, oCtx.currentTime + fStartOffset);
						oGain.gain.exponentialRampToValueAtTime(0.001, oCtx.currentTime + fStartOffset + fDuration);
						oOsc.connect(oGain);
						oGain.connect(oCtx.destination);
						oOsc.start(oCtx.currentTime + fStartOffset);
						oOsc.stop(oCtx.currentTime + fStartOffset + fDuration);
					};

					if (sKind === "success") {
						fnBeep(880, 0, 0.08, "sine");
						fnBeep(1174.66, 0.09, 0.12, "sine");
					} else if (sKind === "warning") {
						fnBeep(523.25, 0, 0.11, "triangle");
						fnBeep(440, 0.13, 0.14, "triangle");
					} else {
						fnBeep(220, 0, 0.14, "sawtooth");
						fnBeep(165, 0.16, 0.2, "sawtooth");
					}
				} catch {
					// Audio playback may be blocked prior to user gesture
				}
			}
		});
	}
);
