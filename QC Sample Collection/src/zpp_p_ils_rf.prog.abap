*&---------------------------------------------------------------------*
*& Module Pool      ZPP_P_ILS_RF
*& Recreated from:  ZPP_P_ILS (Transaction ZPPLIS)
*& Description:     QC Physical Sample Collection & RF Barcode Scanner
*&                  Reuses ZPPLIS (ZPP_P_ILS) tables & logic with:
*&                  - Continuous SU/HU barcode scan & leading-zero strip
*&                  - CEIL(SQRT(N)) + 1 (capped at N) calculation
*&                  - Logged-in user defaults & lot status/stock checks
*&---------------------------------------------------------------------*
PROGRAM zpp_p_ils_rf.

*======================================================================*
* 1. GLOBAL DATA (Recreated from ZPP_P_ILS_TOP)
*======================================================================*
DATA : scont_1(8) TYPE c VALUE 'CUS1'.
DATA : scont              TYPE REF TO cl_gui_custom_container,
       sgrid              TYPE REF TO cl_gui_alv_grid,
       spcont             TYPE REF TO cl_gui_custom_container,
       spgrid             TYPE REF TO cl_gui_alv_grid,
       gt_selected_rows   TYPE lvc_t_row WITH HEADER LINE,
       gt_selected_rows1  TYPE lvc_t_row WITH HEADER LINE,
       gw_selected_rows   TYPE lvc_s_row,
       xfcat              TYPE TABLE OF lvc_s_fcat WITH HEADER LINE,
       xsort              TYPE TABLE OF lvc_s_sort WITH HEADER LINE,
       sgrid_data_changed TYPE REF TO cl_alv_changed_data_protocol.

DATA : fieldcatalog TYPE TABLE OF lvc_s_fcat WITH HEADER LINE,
       w_fieldcat   TYPE lvc_s_fcat,
       lv_pos       TYPE i VALUE 0.
DATA : wa_layout TYPE lvc_s_layo.
DATA : sa(1) TYPE c VALUE 'A' .
DATA : x TYPE disvariant.
DATA : gv_sel_valid TYPE char01.

TYPES: BEGIN OF ty_alv_item.
         INCLUDE TYPE zpp_t_003.
TYPES:   rowcolor TYPE char4,
       END OF ty_alv_item.

DATA: gs_header  TYPE zpp_t_002,
      gs_header1 TYPE zpp_t_002,
      it_header  TYPE TABLE OF zpp_t_002,
      gs_item    TYPE ty_alv_item,
      it_item    TYPE TABLE OF ty_alv_item,
      it_item1   TYPE TABLE OF zpp_t_003,
      it_item2   TYPE TABLE OF zpp_t_003.
DATA: zsl1 TYPE char4.

DATA: lv_plant_desc TYPE char30.

DATA: v1            TYPE f,
      v2            TYPE f,
      lv_zsqrt_pack TYPE tapos.

DATA: it_ret TYPE TABLE OF bdcmsgcoll.
DATA: it_return1 TYPE TABLE OF ddshretval.
DATA: lv_status TYPE char4.
DATA: zsl2 TYPE char4.

DATA: lv_lot_number    TYPE bapi2045d_il0-insplot,
      lv_return        TYPE bapireturn1,
      lv_language      TYPE bapi2045la,
      lt_system_status TYPE STANDARD TABLE OF bapi2045ss,
      lt_user_status   TYPE STANDARD TABLE OF bapi2045us.

" RF Barcode Scanner & Live Progress Additions
DATA: gv_scan_barcode   TYPE char40,
      gv_scanned_count  TYPE i,
      gv_counter_disp   TYPE char60,
      gv_scan_msg       TYPE char120,
      gv_scan_msg_typ   TYPE char1,
      gv_lot_ud_closed  TYPE abap_bool.

*======================================================================*
* 2. PBO MODULES (Recreated from ZPP_P_ILS_O01)
*======================================================================*
MODULE status_9001 OUTPUT.
  SET PF-STATUS 'PF_9001'.
  SET TITLEBAR 'T_9001'.
ENDMODULE.

MODULE status_9002 OUTPUT.
  SET PF-STATUS 'PF_9002'.
  SET TITLEBAR 'T_9002'.

  DATA: lt_values TYPE vrm_values,
        ls_values LIKE LINE OF lt_values.
  IF lt_values IS INITIAL.
    ls_values-key  = 'SAMPLE PICKED'.
    APPEND ls_values TO lt_values.
    ls_values-key  = 'RELEASED'.
    APPEND ls_values TO lt_values.
  ENDIF.
  CALL FUNCTION 'VRM_SET_VALUES'
    EXPORTING
      id              = 'GS_HEADER-ZSTATUS'
      values          = lt_values
    EXCEPTIONS
      id_illegal_name = 1
      OTHERS          = 2.

  PERFORM update_scanned_counter_9002.
  PERFORM display_alv_9002.

  DATA(lv_req_9002) = CONV i( gs_header-zsqrt_pack ).
  IF ( lv_req_9002 > 0 AND gv_scanned_count >= lv_req_9002 ) OR gv_lot_ud_closed = abap_true.
    LOOP AT SCREEN.
      IF screen-name = 'GV_SCAN_BARCODE' OR screen-name = 'BTN_SCAN'.
        screen-input = 0.
        MODIFY SCREEN.
      ENDIF.
    ENDLOOP.
    IF lv_req_9002 > 0 AND gv_scanned_count >= lv_req_9002.
      gv_scan_msg_typ = 'S'.
      gv_scan_msg     = 'Sample collection scan completed.'.
    ELSEIF gv_lot_ud_closed = abap_true AND gv_scan_msg IS INITIAL.
      gv_scan_msg_typ = 'W'.
      gv_scan_msg     = 'Inspection Lot is already released / Usage Decision closed.'.
    ENDIF.
  ELSE.
    SET CURSOR FIELD 'GV_SCAN_BARCODE'.
  ENDIF.
ENDMODULE.

*======================================================================*
* 3. PAI MODULES (Recreated from ZPP_P_ILS_I01 + RF SCAN Handler)
*======================================================================*
MODULE user_command_9001 INPUT.
  CASE sy-ucomm.
    WHEN 'BACK' OR 'EXIT' OR 'CANCEL'.
      CLEAR gs_header.
      LEAVE PROGRAM.
    WHEN 'ENTER' OR 'EXEC'.
      PERFORM validation_enter_9001.
  ENDCASE.
ENDMODULE.

MODULE user_command_9002 INPUT.
  CASE sy-ucomm.
    WHEN 'BACK'.
      PERFORM free_alv_9002.
      REFRESH it_item.
      CLEAR: gs_header, gv_scan_barcode, gv_scan_msg, gv_counter_disp.
      LEAVE TO SCREEN 9001.
    WHEN 'EXIT' OR 'CANCEL'.
      PERFORM free_alv_9002.
      LEAVE TO SCREEN 0.
    WHEN 'ENTER'.
      IF gv_scan_barcode IS NOT INITIAL.
        PERFORM process_barcode_scan_9002.
      ELSE.
        IF sgrid IS BOUND.
          CALL METHOD sgrid->check_changed_data
            IMPORTING
              e_valid = gv_sel_valid.
        ENDIF.
        PERFORM emp_desc_9002.
      ENDIF.
    WHEN 'SCAN'.
      PERFORM process_barcode_scan_9002.
    WHEN 'SAVE'.
      PERFORM save_data_9002.
      IF gv_scan_msg_typ <> 'E'.
        PERFORM free_alv_9002.
        REFRESH: it_item.
        LEAVE TO SCREEN 9001.
      ENDIF.
    WHEN 'SELECTALL'.
      PERFORM select_all.
    WHEN 'DESELECTAL'.
      PERFORM deselect_all.
  ENDCASE.
ENDMODULE.

FORM select_all.
  IF sy-dynnr = '9002'.
    IF it_item IS NOT INITIAL.
      LOOP AT it_item ASSIGNING FIELD-SYMBOL(<fs_item>).
        <fs_item>-zs_status = 'X'.
      ENDLOOP.
      PERFORM update_scanned_counter_9002.
      PERFORM refresh_alv_9002.
    ENDIF.
  ENDIF.
ENDFORM.

FORM deselect_all.
  IF sy-dynnr = '9002'.
    IF it_item IS NOT INITIAL.
      LOOP AT it_item ASSIGNING FIELD-SYMBOL(<fs_item>).
        <fs_item>-zs_status = ' '.
      ENDLOOP.
      CLEAR: gv_scan_msg, gv_scan_msg_typ.
      PERFORM update_scanned_counter_9002.
      PERFORM refresh_alv_9002.
    ENDIF.
  ENDIF.
ENDFORM.

MODULE f4_help1 INPUT.
  SELECT FROM zqm_t_005 FIELDS picked_by_u WHERE plant = @gs_header-zwerk INTO TABLE @DATA(it_lfa1).
  REFRESH: it_return1.
  CALL FUNCTION 'F4IF_INT_TABLE_VALUE_REQUEST'
    EXPORTING
      retfield        = 'PICKED_BY_U'
      dynpprog        = sy-repid
      dynpnr          = sy-dynnr
      dynprofield     = 'GS_HEADER-ZSAMPLE_P'
      value_org       = 'S'
    TABLES
      value_tab       = it_lfa1
      return_tab      = it_return1
    EXCEPTIONS
      parameter_error = 1
      no_values_found = 2
      OTHERS          = 3.
ENDMODULE.

MODULE f4_help2 INPUT.
  SELECT FROM zqm_t_005 FIELDS received_by_u WHERE plant = @gs_header-zwerk INTO TABLE @DATA(it_lfa2).
  REFRESH: it_return1.
  CALL FUNCTION 'F4IF_INT_TABLE_VALUE_REQUEST'
    EXPORTING
      retfield        = 'RECEIVED_BY_U'
      dynpprog        = sy-repid
      dynpnr          = sy-dynnr
      dynprofield     = 'GS_HEADER-ZSAMPLE_R'
      value_org       = 'S'
    TABLES
      value_tab       = it_lfa2
      return_tab      = it_return1
    EXCEPTIONS
      parameter_error = 1
      no_values_found = 2
      OTHERS          = 3.
ENDMODULE.

*======================================================================*
* 4. FORM ROUTINES (Recreated from ZPP_P_ILS_F01 + RF Enhancements)
*======================================================================*
FORM validation_enter_9001.
  IF gs_header-zprueflos IS NOT INITIAL.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING
        input  = gs_header-zprueflos
      IMPORTING
        output = gs_header-zprueflos.

    SELECT SINGLE prueflos, stat34, stat35
      INTO @DATA(wa_qals_chk)
      FROM qals
      WHERE prueflos = @gs_header-zprueflos.

    IF sy-subrc = 0 AND wa_qals_chk-prueflos IS NOT INITIAL.
      PERFORM validation_status_9001.
      PERFORM get_status_9002.
      PERFORM get_data_9002.

      IF it_item IS INITIAL.
        MESSAGE |No WM/HU packages (TO/SU) created yet for Lot { gs_header-zprueflos ALPHA = OUT }.| TYPE 'S' DISPLAY LIKE 'W'.
      ELSEIF gv_lot_ud_closed = abap_true.
        MESSAGE |Inspection Lot { gs_header-zprueflos ALPHA = OUT } already has Usage Decision / is closed.| TYPE 'S' DISPLAY LIKE 'W'.
      ENDIF.

      CLEAR: gv_scan_barcode, gv_scan_msg, gv_scan_msg_typ.
      CALL SCREEN 9002.
    ELSE.
      MESSAGE 'Please Enter Valid Inspection Lot Number' TYPE 'E'.
    ENDIF.
  ENDIF.
ENDFORM.

FORM validation_status_9001.
  gv_lot_ud_closed = abap_false.
  IF gs_header-zprueflos IS NOT INITIAL.
    lv_lot_number = gs_header-zprueflos.
    lv_language   = sy-langu.
    REFRESH: lt_system_status, lt_user_status.
    CLEAR: lv_return.
    CALL FUNCTION 'BAPI_INSPLOT_GETSTATUS'
      EXPORTING
        number        = lv_lot_number
        language      = lv_language
      IMPORTING
        return        = lv_return
      TABLES
        system_status = lt_system_status
        user_status   = lt_user_status.

    LOOP AT lt_system_status INTO DATA(ls_sys_stat).
      IF ls_sys_stat-sys_status = 'I0224' OR ls_sys_stat-sys_status = 'I0220'.
        gv_lot_ud_closed = abap_true.
      ENDIF.
    ENDLOOP.
  ENDIF.
ENDFORM.

FORM get_status_9002.
  SELECT * FROM zpp_t_002 INTO TABLE @DATA(it_zpp_t_002) WHERE zprueflos = @gs_header-zprueflos.
  IF it_zpp_t_002 IS NOT INITIAL.
    READ TABLE it_zpp_t_002 INTO DATA(wa_zpp_t_002) WITH KEY zprueflos = gs_header-zprueflos.
    IF sy-subrc = 0.
      gs_header-zstatus        = wa_zpp_t_002-zstatus.
      gs_header-zsample_p      = wa_zpp_t_002-zsample_p.
      gs_header-zsample_r      = wa_zpp_t_002-zsample_r.
      gs_header-zsample_p_desc = wa_zpp_t_002-zsample_p_desc.
      gs_header-zsample_r_desc = wa_zpp_t_002-zsample_r_desc.
      IF wa_zpp_t_002-zstatus = 'RELEASED'.
        gv_lot_ud_closed = abap_true.
      ENDIF.
    ENDIF.
  ELSE.
    gs_header-zstatus   = 'SAMPLE PICKED'.
    gs_header-zsample_p = sy-uname.
    gs_header-zsample_r = sy-uname.
    PERFORM emp_desc_9002.
  ENDIF.
ENDFORM.

FORM calc_sqrt_samples USING iv_total TYPE tapos
                       CHANGING cv_req TYPE tapos.
  DATA: lv_n    TYPE i,
        lv_calc TYPE i.
  lv_n = iv_total.
  IF lv_n <= 0.
    cv_req = 0.
    RETURN.
  ENDIF.
  v1 = lv_n.
  CALL METHOD cl_foev_builtins=>square_root
    EXPORTING
      im_number = v1
    IMPORTING
      ex_result = v2.
  lv_calc = ceil( v2 ) + 1.
  IF lv_calc > lv_n.
    lv_calc = lv_n.
  ENDIF.
  cv_req = lv_calc.
ENDFORM.

FORM get_data_9002.
  REFRESH: it_item.
  SELECT * FROM qals INTO TABLE @DATA(it_qals) WHERE prueflos = @gs_header-zprueflos.
  SELECT * FROM zpp_t_003 INTO TABLE @DATA(it_zpp_t_003_val) WHERE zprueflos = @gs_header-zprueflos.

  IF it_qals IS NOT INITIAL.
    SELECT mblnr, mjahr, zeile, tbnum, tbpos, hsdat, werks, charg
      FROM mseg
      INTO TABLE @DATA(it_mseg)
      FOR ALL ENTRIES IN @it_qals
      WHERE charg = @it_qals-charg
        AND mblnr = @it_qals-mblnr
        AND mjahr = @it_qals-mjahr
        AND werks = @it_qals-werk.

    IF it_mseg IS NOT INITIAL.
      SELECT tbnum, tbpos, matnr, tanum, werks
        FROM ltbp
        INTO TABLE @DATA(it_ltbp)
        FOR ALL ENTRIES IN @it_mseg
        WHERE tbnum = @it_mseg-tbnum
          AND tbpos = @it_mseg-tbpos
          AND werks = @it_mseg-werks
          AND charg = @it_mseg-charg
          AND tanum <> '0000000000'.

      IF it_ltbp IS NOT INITIAL.
        SELECT lgnum, tanum, tapos, tbpos, matnr, nlenr, vista
          FROM ltap
          INTO TABLE @DATA(it_ltap)
          FOR ALL ENTRIES IN @it_ltbp
          WHERE tanum = @it_ltbp-tanum
            AND tbpos = @it_ltbp-tbpos
            AND matnr = @it_ltbp-matnr.
        SORT it_ltap DESCENDING BY tapos.
      ENDIF.
    ENDIF.

    SELECT werks, name1
      FROM t001w
      INTO TABLE @DATA(it_t001w)
      FOR ALL ENTRIES IN @it_qals
      WHERE werks = @it_qals-werk.

    SELECT herkunft, herktxt
      FROM tq31t
      INTO TABLE @DATA(it_tq31t)
      FOR ALL ENTRIES IN @it_qals
      WHERE herkunft = @it_qals-herkunft
        AND sprache  = @sy-langu.

    SELECT lenum, lgtyp, charg, werks, gesme, gewei
      FROM lqua
      INTO TABLE @DATA(it_lqua)
      FOR ALL ENTRIES IN @it_qals
      WHERE charg = @it_qals-charg
        AND werks = @it_qals-werk
        AND lgtyp IN ('Z01','QC1').
  ENDIF.

  READ TABLE it_qals INTO DATA(wa_qals) WITH KEY prueflos = gs_header-zprueflos.
  IF sy-subrc = 0.
    gs_header-zwerk = wa_qals-werk.
    CALL FUNCTION 'CONVERSION_EXIT_MATN1_OUTPUT'
      EXPORTING
        input  = wa_qals-matnr
      IMPORTING
        output = gs_header-zmatnr.
    gs_header-zmaktx    = wa_qals-ktextmat.
    gs_header-zcharg    = wa_qals-charg.
    gs_header-zlgort    = wa_qals-lagortchrg.
    gs_header-zlichn    = wa_qals-lichn.
    gs_header-zherkunft = wa_qals-herkunft.
    gs_header-zart      = wa_qals-art.
    gs_header-zvfdat    = wa_qals-vfdat.
    IF wa_qals-stat35 = 'X'.
      gv_lot_ud_closed = abap_true.
    ENDIF.
  ENDIF.

  READ TABLE it_t001w INTO DATA(wa_t001w) WITH KEY werks = gs_header-zwerk.
  IF sy-subrc = 0.
    lv_plant_desc = wa_t001w-name1.
  ENDIF.

  READ TABLE it_tq31t INTO DATA(wa_tq31t) WITH KEY herkunft = gs_header-zherkunft.
  IF sy-subrc = 0.
    gs_header-zherktxt = wa_tq31t-herktxt.
  ENDIF.

  READ TABLE it_mseg INTO DATA(wa_mseg) WITH KEY charg = wa_qals-charg mjahr = wa_qals-mjahr.
  IF sy-subrc = 0.
    gs_header-zhsdat = wa_mseg-hsdat.
  ENDIF.

  READ TABLE it_ltbp INTO DATA(wa_ltbp) WITH KEY tbnum = wa_mseg-tbnum werks = wa_mseg-werks.
  READ TABLE it_ltap INTO DATA(wa_ltap) WITH KEY tbpos = wa_ltbp-tbpos matnr = wa_ltbp-matnr.
  IF sy-subrc = 0.
    gs_header-ztotal_pack = lines( it_ltap ).
    PERFORM calc_sqrt_samples USING gs_header-ztotal_pack CHANGING gs_header-zsqrt_pack.
  ENDIF.

  IF gs_header-zprueflos+0(2) EQ '09'.
    gs_header-ztotal_pack = lines( it_lqua ).
    PERFORM calc_sqrt_samples USING gs_header-ztotal_pack CHANGING gs_header-zsqrt_pack.
  ENDIF.

  IF it_zpp_t_003_val IS INITIAL.
    SORT it_ltap ASCENDING BY tapos.
    CLEAR zsl1.
    LOOP AT it_ltap INTO DATA(wa_ltap2) WHERE tanum = wa_ltbp-tanum AND matnr = wa_ltbp-matnr.
      zsl1 = zsl1 + 1.
      gs_item-zsl       = zsl1.
      CONDENSE gs_item-zsl NO-GAPS.
      gs_item-zprueflos = gs_header-zprueflos.
      gs_item-znlenr    = |{ wa_ltap2-nlenr ALPHA = OUT }|.
      CONDENSE gs_item-znlenr NO-GAPS.
      gs_item-zvista    = wa_ltap2-vista.
      APPEND gs_item TO it_item.
      CLEAR gs_item.
    ENDLOOP.

    IF gs_header-zprueflos+0(2) EQ '09'.
      SORT it_lqua ASCENDING BY lenum.
      LOOP AT it_lqua INTO DATA(wa_lqua) WHERE charg = wa_qals-charg.
        zsl1 = zsl1 + 1.
        gs_item-zsl       = zsl1.
        CONDENSE gs_item-zsl NO-GAPS.
        gs_item-zprueflos = gs_header-zprueflos.
        gs_item-znlenr    = |{ wa_lqua-lenum ALPHA = OUT }|.
        CONDENSE gs_item-znlenr NO-GAPS.
        gs_item-zvista    = wa_lqua-gesme.
        APPEND gs_item TO it_item.
        CLEAR gs_item.
      ENDLOOP.
    ENDIF.
  ELSE.
    LOOP AT it_zpp_t_003_val INTO DATA(wa_zpp_t_003_val) WHERE zprueflos = gs_header-zprueflos.
      gs_item-zprueflos = gs_header-zprueflos.
      gs_item-zsl       = wa_zpp_t_003_val-zsl.
      CONDENSE gs_item-zsl NO-GAPS.
      gs_item-znlenr    = wa_zpp_t_003_val-znlenr.
      gs_item-zvista    = wa_zpp_t_003_val-zvista.
      gs_item-zs_status = wa_zpp_t_003_val-zs_status.
      APPEND gs_item TO it_item.
      CLEAR gs_item.
    ENDLOOP.
    gs_header-ztotal_pack = lines( it_item ).
    PERFORM calc_sqrt_samples USING gs_header-ztotal_pack CHANGING gs_header-zsqrt_pack.
  ENDIF.

  IF gs_header-zprueflos+0(2) EQ '04'.
    SELECT FROM vepo
      FIELDS venum, vepos, charg, wdatu, vfdat
      WHERE charg = @gs_header-zcharg
      INTO TABLE @DATA(lt_vepo).

    IF sy-subrc IS INITIAL.
      gs_header-ztotal_pack = lines( lt_vepo ).
      PERFORM calc_sqrt_samples USING gs_header-ztotal_pack CHANGING gs_header-zsqrt_pack.
      gs_header-zhsdat = VALUE #( lt_vepo[ 1 ]-wdatu OPTIONAL ).
      gs_header-zvfdat = VALUE #( lt_vepo[ 1 ]-vfdat OPTIONAL ).

      SELECT FROM vekp
        FIELDS 0 AS zsl, @gs_header-zprueflos AS zprueflos, exidv AS znlenr, ntgew AS zvista
        WHERE venum IN ( SELECT FROM vepo FIELDS venum WHERE charg = @gs_header-zcharg )
        INTO TABLE @DATA(lt_vekp).

      SELECT zprueflos, znlenr, zs_status FROM zpp_t_003 INTO TABLE @DATA(it_a)
        WHERE zprueflos = @gs_header-zprueflos.

      DATA: wa_item TYPE ty_alv_item.
      REFRESH it_item.
      LOOP AT lt_vekp ASSIGNING FIELD-SYMBOL(<ls>).
        <ls>-zsl = sy-tabix.
        it_item = VALUE #( BASE it_item ( CORRESPONDING #( <ls> ) ) ).
        READ TABLE it_a INTO DATA(gs_a) WITH KEY znlenr = <ls>-znlenr.
        IF sy-subrc EQ 0.
          wa_item-zs_status = gs_a-zs_status.
          MODIFY it_item FROM wa_item TRANSPORTING zs_status WHERE znlenr = <ls>-znlenr.
        ENDIF.
      ENDLOOP.
    ENDIF.
  ENDIF.

  IF gs_header-zprueflos+0(2) EQ '05'.
    SELECT q~prueflos, m~mblnr, m~charg, v~vbeln, v~posnr, v~venum, v~vepos, v~wdatu, v~vfdat
      FROM qals AS q
      LEFT OUTER JOIN mseg AS m ON ( q~mblnr EQ m~mblnr AND q~charg EQ m~charg )
      LEFT OUTER JOIN vepo AS v ON ( v~vbeln EQ m~vbeln_im AND v~posnr EQ m~vbelp_im )
      INTO TABLE @DATA(lt_vepo2)
      WHERE q~prueflos EQ @gs_header-zprueflos.

    gs_header-ztotal_pack = lines( lt_vepo2 ).
    PERFORM calc_sqrt_samples USING gs_header-ztotal_pack CHANGING gs_header-zsqrt_pack.
    gs_header-zhsdat = VALUE #( lt_vepo2[ 1 ]-wdatu OPTIONAL ).
    gs_header-zvfdat = VALUE #( lt_vepo2[ 1 ]-vfdat OPTIONAL ).

    IF lt_vepo2 IS NOT INITIAL.
      SELECT exidv2 AS znlenr, ntgew AS zvista
        FROM vekp
        FOR ALL ENTRIES IN @lt_vepo2
        WHERE venum = @lt_vepo2-venum
        INTO TABLE @DATA(lt_vekp2).

      SELECT zprueflos, znlenr, zs_status FROM zpp_t_003 INTO TABLE @it_a
        WHERE zprueflos = @gs_header-zprueflos.

      REFRESH it_item.
      SORT lt_vekp2 BY znlenr ASCENDING.
      LOOP AT lt_vekp2 ASSIGNING FIELD-SYMBOL(<ls2>).
        wa_item-zsl       = sy-tabix.
        wa_item-zprueflos = gs_header-zprueflos.
        wa_item-znlenr    = <ls2>-znlenr.
        wa_item-zvista    = <ls2>-zvista.
        APPEND wa_item TO it_item.
        CLEAR wa_item.
        READ TABLE it_a INTO gs_a WITH KEY znlenr = <ls2>-znlenr.
        IF sy-subrc EQ 0.
          wa_item-zs_status = gs_a-zs_status.
          MODIFY it_item FROM wa_item TRANSPORTING zs_status WHERE znlenr = <ls2>-znlenr.
        ENDIF.
      ENDLOOP.
    ENDIF.
  ENDIF.

  PERFORM update_scanned_counter_9002.
ENDFORM.

FORM update_scanned_counter_9002.
  gv_scanned_count = 0.
  LOOP AT it_item ASSIGNING FIELD-SYMBOL(<fs_cnt>).
    IF <fs_cnt>-zs_status = 'X'.
      <fs_cnt>-rowcolor = 'C510'.
      gv_scanned_count = gv_scanned_count + 1.
    ELSE.
      CLEAR <fs_cnt>-rowcolor.
    ENDIF.
  ENDLOOP.
  DATA(lv_req) = CONV i( gs_header-zsqrt_pack ).
  DATA(lv_tot) = CONV i( gs_header-ztotal_pack ).
  gv_counter_disp = |Scanned: { gv_scanned_count }/{ lv_req } (Total: { lv_tot })|.
ENDFORM.

FORM process_barcode_scan_9002.
  DATA: lv_scan_clean TYPE string,
        lv_item_clean TYPE string,
        lv_found      TYPE abap_bool VALUE abap_false,
        lv_req        TYPE i.

  IF sgrid IS BOUND.
    CALL METHOD sgrid->check_changed_data
      IMPORTING
        e_valid = gv_sel_valid.
  ENDIF.

  PERFORM update_scanned_counter_9002.
  lv_req = CONV i( gs_header-zsqrt_pack ).

  IF gv_lot_ud_closed = abap_true.
    CLEAR gv_scan_barcode.
    gv_scan_msg_typ = 'W'.
    gv_scan_msg     = 'Inspection Lot is already released / Usage Decision closed.'.
    MESSAGE gv_scan_msg TYPE 'S' DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

  IF lv_req > 0 AND gv_scanned_count >= lv_req.
    CLEAR gv_scan_barcode.
    gv_scan_msg_typ = 'S'.
    gv_scan_msg     = 'Sample collection scan completed.'.
    MESSAGE gv_scan_msg TYPE 'S'.
    RETURN.
  ENDIF.

  lv_scan_clean = condense( CONV string( gv_scan_barcode ) ).
  SHIFT lv_scan_clean LEFT DELETING LEADING '0'.
  CLEAR gv_scan_barcode.

  IF lv_scan_clean IS INITIAL.
    gv_scan_msg_typ = 'E'.
    gv_scan_msg     = 'Please scan or enter a valid SU/HU barcode.'.
    MESSAGE gv_scan_msg TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  LOOP AT it_item ASSIGNING FIELD-SYMBOL(<fs_scan>).
    lv_item_clean = condense( CONV string( <fs_scan>-znlenr ) ).
    SHIFT lv_item_clean LEFT DELETING LEADING '0'.
    IF lv_item_clean = lv_scan_clean.
      lv_found = abap_true.
      IF <fs_scan>-zs_status = 'X'.
        gv_scan_msg_typ = 'W'.
        gv_scan_msg     = |SU/HU { lv_item_clean } already scanned for sample (Yes).|.
        MESSAGE gv_scan_msg TYPE 'S' DISPLAY LIKE 'W'.
      ELSE.
        <fs_scan>-zs_status = 'X'.
        PERFORM update_scanned_counter_9002.
        gv_scan_msg_typ = 'S'.
        IF lv_req > 0 AND gv_scanned_count >= lv_req.
          gv_scan_msg = 'Sample collection scan completed.'.
        ELSE.
          gv_scan_msg = |SU/HU { lv_item_clean } verified ({ gv_scanned_count }/{ lv_req }).|.
        ENDIF.
        MESSAGE gv_scan_msg TYPE 'S'.
      ENDIF.
      EXIT.
    ENDIF.
  ENDLOOP.

  IF lv_found = abap_false.
    gv_scan_msg_typ = 'E'.
    gv_scan_msg     = |Invalid SU/HU! Does not belong to Inspection Lot { gs_header-zprueflos ALPHA = OUT }.|.
    MESSAGE gv_scan_msg TYPE 'S' DISPLAY LIKE 'E'.
  ENDIF.

  PERFORM update_scanned_counter_9002.
  PERFORM refresh_alv_9002.
ENDFORM.

FORM display_alv_9002.
  IF scont IS INITIAL.
    REFRESH: fieldcatalog.
    SELECT SINGLE FROM zpp_t_002 FIELDS zprueflos WHERE zprueflos = @gs_header-zprueflos INTO @DATA(ls_value).

    CLEAR w_fieldcat.
    w_fieldcat-fieldname  = 'ZSL'.
    w_fieldcat-col_pos    = 1.
    w_fieldcat-datatype   = 'CHAR'.
    w_fieldcat-inttype    = 'C'.
    w_fieldcat-intlen     = 4.
    w_fieldcat-convexit   = ' '.
    w_fieldcat-coltext    = 'Serial No.'.
    w_fieldcat-reptext    = 'Serial No.'.
    w_fieldcat-scrtext_l  = 'Serial No.'.
    w_fieldcat-scrtext_m  = 'Serial'.
    w_fieldcat-scrtext_s  = 'Sr.No'.
    w_fieldcat-outputlen  = 5.
    w_fieldcat-just       = 'C'.
    w_fieldcat-fix_column = 'X'.
    APPEND w_fieldcat TO fieldcatalog.

    CLEAR w_fieldcat.
    w_fieldcat-fieldname  = 'ZNLENR'.
    w_fieldcat-col_pos    = 2.
    w_fieldcat-datatype   = 'CHAR'.
    w_fieldcat-inttype    = 'C'.
    w_fieldcat-intlen     = 20.
    w_fieldcat-convexit   = 'ALPHA'.
    w_fieldcat-coltext    = 'SU/HU Number'.
    w_fieldcat-reptext    = 'SU/HU Number'.
    w_fieldcat-scrtext_l  = 'SU/HU Number'.
    w_fieldcat-scrtext_m  = 'SU/HU No.'.
    w_fieldcat-scrtext_s  = 'SU/HU'.
    w_fieldcat-outputlen  = 12.
    w_fieldcat-fix_column = 'X'.
    APPEND w_fieldcat TO fieldcatalog.

    CLEAR w_fieldcat.
    w_fieldcat-fieldname  = 'ZVISTA'.
    w_fieldcat-col_pos    = 3.
    w_fieldcat-ref_table  = 'ZPP_T_003'.
    w_fieldcat-ref_field  = 'ZVISTA'.
    w_fieldcat-coltext    = 'SU/HU QTY'.
    w_fieldcat-reptext    = 'SU/HU QTY'.
    w_fieldcat-scrtext_l  = 'SU/HU QTY'.
    w_fieldcat-scrtext_m  = 'SU QTY'.
    w_fieldcat-scrtext_s  = 'QTY'.
    w_fieldcat-outputlen  = 8.
    w_fieldcat-just       = 'R'.
    w_fieldcat-fix_column = 'X'.
    APPEND w_fieldcat TO fieldcatalog.

    CLEAR w_fieldcat.
    w_fieldcat-fieldname  = 'ZS_STATUS'.
    w_fieldcat-col_pos    = 4.
    w_fieldcat-datatype   = 'CHAR'.
    w_fieldcat-inttype    = 'C'.
    w_fieldcat-intlen     = 1.
    w_fieldcat-convexit   = ' '.
    w_fieldcat-coltext    = 'Sample'.
    w_fieldcat-reptext    = 'Sample'.
    w_fieldcat-scrtext_l  = 'Sample (Yes)'.
    w_fieldcat-scrtext_m  = 'Sample'.
    w_fieldcat-scrtext_s  = 'Tick'.
    w_fieldcat-checkbox   = 'X'.
    w_fieldcat-outputlen  = 5.
    w_fieldcat-just       = 'C'.
    w_fieldcat-edit       = COND #( WHEN ls_value IS NOT INITIAL OR gv_lot_ud_closed = abap_true THEN ' ' ELSE 'X' ).
    w_fieldcat-fix_column = 'X'.
    APPEND w_fieldcat TO fieldcatalog.

    CLEAR wa_layout.
    wa_layout-cwidth_opt = ' '.
    wa_layout-zebra      = 'X'.
    wa_layout-info_fname = 'ROWCOLOR'.

    CREATE OBJECT scont EXPORTING container_name = scont_1.
    CREATE OBJECT sgrid EXPORTING i_parent = scont.
    CALL METHOD sgrid->set_table_for_first_display
      EXPORTING
        is_variant      = x
        i_save          = sa
        i_default       = 'X'
        is_layout       = wa_layout
      CHANGING
        it_outtab       = it_item
        it_fieldcatalog = fieldcatalog[]
      EXCEPTIONS
        OTHERS          = 1.
    CALL METHOD cl_gui_cfw=>flush.
  ELSE.
    PERFORM refresh_alv_9002.
  ENDIF.
ENDFORM.

FORM refresh_alv_9002.
  IF sgrid IS BOUND.
    DATA(ls_stable) = VALUE lvc_s_stbl( row = 'X' col = 'X' ).
    CALL METHOD sgrid->refresh_table_display
      EXPORTING
        is_stable      = ls_stable
        i_soft_refresh = abap_false
      EXCEPTIONS
        finished       = 1
        OTHERS         = 2.
    CALL METHOD cl_gui_cfw=>flush.
  ENDIF.
ENDFORM.

FORM free_alv_9002.
  IF sgrid IS BOUND.
    CALL METHOD sgrid->free.
    CLEAR sgrid.
  ENDIF.
  IF scont IS BOUND.
    CALL METHOD scont->free.
    CLEAR scont.
  ENDIF.
  REFRESH: fieldcatalog.
ENDFORM.

FORM save_data_9002.
  DATA: ls_db_item TYPE zpp_t_003.
  CLEAR gv_scan_msg_typ.
  IF sgrid IS NOT INITIAL.
    CALL METHOD sgrid->check_changed_data
      IMPORTING
        e_valid = gv_sel_valid.
  ENDIF.

  IF gs_header-zstatus = 'SAMPLE PICKED'.
    SELECT * FROM zpp_t_002 INTO TABLE @DATA(it_zpp_t_0021) WHERE zprueflos = @gs_header-zprueflos.
    IF it_zpp_t_0021 IS NOT INITIAL.
      UPDATE zpp_t_002 SET zstatus        = gs_header-zstatus
                           zsample_r      = gs_header-zsample_r
                           zsample_r_desc = gs_header-zsample_r_desc
                           zsample_p      = gs_header-zsample_p
                           zsample_p_desc = gs_header-zsample_p_desc
                     WHERE zprueflos = gs_header-zprueflos.

      REFRESH it_item1.
      LOOP AT it_item INTO DATA(gs_item1).
        ls_db_item-zprueflos = gs_item1-zprueflos.
        ls_db_item-zsl       = gs_item1-zsl.
        ls_db_item-znlenr    = gs_item1-znlenr.
        ls_db_item-zvista    = gs_item1-zvista.
        ls_db_item-zs_status = gs_item1-zs_status.
        APPEND ls_db_item TO it_item1.
        CLEAR ls_db_item.
      ENDLOOP.
      MODIFY zpp_t_003 FROM TABLE it_item1.
      MESSAGE 'Data saved' TYPE 'S'.

    ELSE.
      CLEAR zsl2.
      REFRESH it_item2.
      LOOP AT it_item INTO DATA(gs_item2).
        ls_db_item-zprueflos = gs_item2-zprueflos.
        ls_db_item-zsl       = gs_item2-zsl.
        ls_db_item-znlenr    = gs_item2-znlenr.
        ls_db_item-zvista    = gs_item2-zvista.
        ls_db_item-zs_status = gs_item2-zs_status.
        IF ls_db_item-zs_status IS NOT INITIAL.
          zsl2 = zsl2 + 1.
        ENDIF.
        APPEND ls_db_item TO it_item2.
        CLEAR ls_db_item.
      ENDLOOP.

      IF CONV i( zsl2 ) = CONV i( gs_header-zsqrt_pack ).
        INSERT INTO zpp_t_002 VALUES gs_header.
        MODIFY zpp_t_003 FROM TABLE it_item2.
        MESSAGE 'Data saved' TYPE 'S'.
      ELSE.
        gv_scan_msg_typ = 'E'.
        MESSAGE |Please select { CONV i( gs_header-zsqrt_pack ) } required samples (ceil(sqrt(N))+1).| TYPE 'S' DISPLAY LIKE 'E'.
      ENDIF.
    ENDIF.
  ENDIF.

  IF gs_header-zstatus = 'RELEASED'.
    SELECT * FROM zpp_t_002 INTO TABLE @DATA(gt_zpp_t_002)
      WHERE zprueflos = @gs_header-zprueflos
        AND zstatus NE 'RELEASED'.
    IF sy-subrc EQ 4.
      gv_scan_msg_typ = 'E'.
      MESSAGE |{ gs_header-zprueflos } is already released.| TYPE 'E'.
    ELSE.
      IF gs_header-zsample_r IS NOT INITIAL AND gs_header-zsample_p IS NOT INITIAL.
        DATA: lv_zprueflos TYPE qplos.
        lv_zprueflos = gs_header-zprueflos.
        IF gs_header-zprueflos+0(2) = '04'.
          CALL FUNCTION 'ZINSLOT_004_FM'
            EXPORTING
              prueflos = lv_zprueflos
            TABLES
              message  = it_ret.
        ELSE.
          CALL FUNCTION 'ZAM_QM_FM'
            EXPORTING
              iv_prueflos = lv_zprueflos
            TABLES
              et_messtab  = it_ret.
        ENDIF.
        MODIFY zpp_t_002 FROM gs_header.
        MESSAGE 'Sample collection released.' TYPE 'S'.
      ENDIF.
    ENDIF.
  ENDIF.
ENDFORM.

FORM emp_desc_9002.
  SELECT SINGLE FROM zqm_t_005 FIELDS picked_by   WHERE picked_by_u   = @gs_header-zsample_p INTO @gs_header-zsample_p_desc.
  IF sy-subrc <> 0.
    SELECT SINGLE FROM user_addr FIELDS name_textc WHERE bname = @gs_header-zsample_p INTO @gs_header-zsample_p_desc.
  ENDIF.
  SELECT SINGLE FROM zqm_t_005 FIELDS received_by WHERE received_by_u = @gs_header-zsample_r INTO @gs_header-zsample_r_desc.
  IF sy-subrc <> 0.
    SELECT SINGLE FROM user_addr FIELDS name_textc WHERE bname = @gs_header-zsample_r INTO @gs_header-zsample_r_desc.
  ENDIF.
ENDFORM.
