*&---------------------------------------------------------------------*
*& Report ZCREATE_FIORI_SICF_ZRF01
*& Purpose: Register & activate SICF node /sap/bc/zrf01 for Fiori UI
*&          and register Fiori Launchpad Semantic Objects
*&---------------------------------------------------------------------*
REPORT zcreate_fiori_sicf_zrf01.

DATA: lv_parent_guid TYPE icfparguid,
      lv_node_guid   TYPE icfnodguid,
      lv_icf_name    TYPE icfname,
      lv_icf_active  TYPE icfactive,
      lt_handlers    TYPE icfhndlist,
      ls_serdesc     TYPE icfserdesc,
      ls_icfdocu     TYPE icfdocu.

START-OF-SELECTION.

  " 1. Resolve /sap/bc parent node GUID
  CALL METHOD cl_icf_tree=>if_icf_tree~service_from_url
    EXPORTING
      url             = '/sap/bc'
      hostnumber      = 0
      authority_check = space
    IMPORTING
      icfnodguid      = lv_parent_guid
    EXCEPTIONS
      OTHERS          = 1.

  IF sy-subrc <> 0 OR lv_parent_guid IS INITIAL.
    lv_parent_guid = 'EEPI2GLFNOLHN7IW9R54I61RZ'.
  ENDIF.
  WRITE: / 'Parent /sap/bc GUID:', lv_parent_guid.

  " 2. Check if /sap/bc/zrf01 already exists in ICFSERVICE
  CLEAR lv_node_guid.
  SELECT SINGLE icfnodguid FROM icfservice
    INTO @lv_node_guid
    WHERE icfparguid = @lv_parent_guid
      AND icf_name   = 'ZRF01'.

  APPEND 'ZCL_RF_FIORI_HTTP' TO lt_handlers.

  IF lv_node_guid IS INITIAL.
    ls_serdesc-icf_mandt = sy-mandt.
    ls_serdesc-icf_langu = 'E'.
    ls_icfdocu-icf_name   = 'ZRF01'.
    ls_icfdocu-icfparguid = lv_parent_guid.
    ls_icfdocu-icf_langu  = 'E'.
    ls_icfdocu-icf_docu   = 'ZRF01 Fiori Stock Transfer Web UI'.

    CALL METHOD cl_icf_tree=>if_icf_tree~insert_node
      EXPORTING
        icf_name    = 'ZRF01'
        icfparguid  = lv_parent_guid
        icfdocu     = ls_icfdocu
        doculang    = 'E'
        icfserdesc  = ls_serdesc
        icfhandlst  = lt_handlers
        icfactive   = 'X'
        package     = '$TMP'
        application = 'ALL'
      IMPORTING
        icfnodguid  = lv_node_guid
      EXCEPTIONS
        node_already_existing = 1
        OTHERS                = 2.

    IF sy-subrc = 0.
      WRITE: / 'SUCCESS: Created ICF node /sap/bc/zrf01 GUID:', lv_node_guid.
    ELSE.
      WRITE: / 'WARN: insert_node rc =', sy-subrc, 'msgid/no:', sy-msgid, sy-msgno, sy-msgv1.
    ENDIF.
  ELSE.
    WRITE: / 'OK: ICF node /sap/bc/zrf01 already exists GUID:', lv_node_guid.
  ENDIF.

  " 3. Ensure node is active
  CALL METHOD cl_icf_tree=>activate_node
    EXPORTING
      url    = '/sap/bc/zrf01'
    EXCEPTIONS
      OTHERS = 1.
  WRITE: / 'Activate /sap/bc/zrf01 rc =', sy-subrc.

  " 4. Register Fiori Semantic Objects in /UI2/SEMOBJC & /UI2/SEMOBJCT
  DATA: ls_c  TYPE /ui2/semobjc,
        ls_ct TYPE /ui2/semobjct.

  ls_c-sem_obj = 'RFTransfer'.
  INSERT /ui2/semobjc FROM ls_c.
  ls_ct-language     = 'E'.
  ls_ct-sem_obj      = 'RFTransfer'.
  ls_ct-sem_obj_name = 'RFTransfer'.
  ls_ct-sem_obj_text = 'RF Reservation to WM Transfer'.
  MODIFY /ui2/semobjct FROM ls_ct.

  ls_c-sem_obj = 'RFScanner'.
  INSERT /ui2/semobjc FROM ls_c.
  ls_ct-sem_obj      = 'RFScanner'.
  ls_ct-sem_obj_name = 'RFScanner'.
  ls_ct-sem_obj_text = 'RF Barcode Scanner Terminal'.
  MODIFY /ui2/semobjct FROM ls_ct.

  COMMIT WORK AND WAIT.
  WRITE: / 'Fiori Web UI URL: https://172.27.100.32:44300/sap/bc/zrf01?sap-client=220'.
  WRITE: / 'WebGUI Fiori URL: https://172.27.100.32:44300/sap/bc/gui/sap/its/webgui?sap-client=220&~transaction=ZRF01&sap-theme=sap_horizon'.
