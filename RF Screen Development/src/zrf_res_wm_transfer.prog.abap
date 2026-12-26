*&---------------------------------------------------------------------*
*& Program: SAPMZRF_RES_WM_TRANSFER
*& Program Type: Module Pool (M)
*& Description: Single-Screen RF Scanner for Reservation to WM Transfer
*& Author: SAP Techno-Functional Architect
*& Target System: SAP S/4HANA / SAP ECC
*& Transaction Code: ZRF_RESWM / ZRF01
*&---------------------------------------------------------------------*
REPORT sapmzrf_res_wm_transfer.

" ====================================================================
" 1. SCREEN DATA STRUCTURES & DEFINITIONS
" ====================================================================
TYPES:
  BEGIN OF ty_scr0100,
    lgnum     TYPE lgnum,
    rad_res   TYPE char1,
    rad_tr    TYPE char1,
    doc_num   TYPE char10,
    msg       TYPE char80,
    msg2      TYPE char80,
  END OF ty_scr0100.

TYPES:
  BEGIN OF ty_scr0200,
    doc_type     TYPE char3,
    doc_num      TYPE char10,
    item_curr    TYPE char4,
    item_total   TYPE char4,
    item_no      TYPE posnr,
    matnr        TYPE matnr,
    maktx        TYPE char20,
    werks        TYPE werks_d,
    lgort        TYPE lgort_d,
    bwart        TYPE bwart,
    target_qty   TYPE char13,
    open_qty     TYPE char13,
    meins        TYPE meins,
    scan_lbl     TYPE c LENGTH 11,
    exidv_scan   TYPE exidv,
    charg_disp   TYPE charg_d,
    ser_count    TYPE c LENGTH 18,
    vltyp_disp   TYPE lgtyp,
    vlpla_disp   TYPE lgpla,
    lenum_disp   TYPE lenum,
    scan_list    TYPE char80,
    post_qty     TYPE char13,
    status_msg   TYPE char80,
    status_msg2  TYPE char80,
  END OF ty_scr0200.

TYPES:
  ty_rf_doc_header  TYPE zcl_rf_auto_wm_im_transfer=>ty_rf_doc_header,
  ty_rf_doc_item    TYPE zcl_rf_auto_wm_im_transfer=>ty_rf_doc_item,
  tt_rf_doc_item    TYPE zcl_rf_auto_wm_im_transfer=>tt_rf_doc_item,
  ty_hu_stock_info  TYPE zcl_rf_auto_wm_im_transfer=>ty_hu_stock_info,
  ty_posting_result TYPE zcl_rf_auto_wm_im_transfer=>ty_posting_result,
  BEGIN OF ty_pending_hu,
    hu_info  TYPE zcl_rf_auto_wm_im_transfer=>ty_hu_stock_info,
    post_qty TYPE menge_d,
  END OF ty_pending_hu.

DATA:
  g_scr0100   TYPE ty_scr0100,
  g_scr0200   TYPE ty_scr0200,
  ok_code     TYPE sy-ucomm,
  save_ok     TYPE sy-ucomm,
  gv_cursor   TYPE char30.

DATA:
  go_controller  TYPE REF TO zcl_rf_auto_wm_im_transfer,
  gs_header      TYPE ty_rf_doc_header,
  gt_items       TYPE tt_rf_doc_item,
  gs_curr_item   TYPE ty_rf_doc_item,
  gs_hu_info     TYPE ty_hu_stock_info,
  gv_item_idx    TYPE i VALUE 1,
  gt_scanned_hus TYPE STANDARD TABLE OF exidv WITH DEFAULT KEY,
  gt_pending_hus TYPE STANDARD TABLE OF ty_pending_hu WITH DEFAULT KEY.

CONSTANTS:
  c_fcode_enter   TYPE sy-ucomm VALUE 'ENTR',
  c_fcode_post    TYPE sy-ucomm VALUE 'POST',
  c_fcode_next    TYPE sy-ucomm VALUE 'NEXT',
  c_fcode_prev    TYPE sy-ucomm VALUE 'PREV',
  c_fcode_back    TYPE sy-ucomm VALUE 'BACK',
  c_fcode_canc    TYPE sy-ucomm VALUE 'CANC',
  c_fcode_exit    TYPE sy-ucomm VALUE 'EXIT',
  c_fcode_clear   TYPE sy-ucomm VALUE 'CLEA',
  c_fcode_serials TYPE sy-ucomm VALUE 'SERN',
  c_fcode_bins    TYPE sy-ucomm VALUE 'BINS'.

" ====================================================================
" 2. PROCESS BEFORE OUTPUT (PBO) MODULES
" ====================================================================
MODULE status_0100 OUTPUT.
  " Guard against missing GUI status to prevent Message 00264 dump
  SELECT SINGLE progname FROM d344l INTO @DATA(lv_d344l_0100)
    WHERE progname = @sy-repid.
  IF sy-subrc = 0.
    SELECT SINGLE text FROM rsmptexts INTO @DATA(lv_stat_0100)
      WHERE progname = @sy-repid AND obj_type = 'S' AND obj_code = 'STATUS_0100'.
    IF sy-subrc = 0.
      SET PF-STATUS 'STATUS_0100'.
    ENDIF.

    SELECT SINGLE text FROM rsmptexts INTO @DATA(lv_tit_0100)
      WHERE progname = @sy-repid AND obj_type = 'T' AND obj_code = 'TITLE_0100'.
    IF sy-subrc = 0.
      SET TITLEBAR 'TITLE_0100'.
    ENDIF.
  ENDIF.

  IF go_controller IS INITIAL.
    go_controller = NEW zcl_rf_auto_wm_im_transfer( ).
  ENDIF.

  IF g_scr0100-lgnum IS INITIAL.
    GET PARAMETER ID 'LGN' FIELD g_scr0100-lgnum.
    IF g_scr0100-lgnum IS INITIAL.
      SELECT SINGLE lgnum FROM t320 INTO @g_scr0100-lgnum WHERE lgnum = 'W01'.
      IF sy-subrc <> 0.
        g_scr0100-lgnum = '100'.
      ENDIF.
    ENDIF.
  ENDIF.

  IF g_scr0100-rad_res IS INITIAL AND g_scr0100-rad_tr IS INITIAL.
    g_scr0100-rad_res = 'X'.
  ENDIF.

  SET CURSOR FIELD 'G_SCR0100-DOC_NUM'.
ENDMODULE.

MODULE status_0200 OUTPUT.
  " Guard against missing GUI status to prevent Message 00264 dump
  SELECT SINGLE progname FROM d344l INTO @DATA(lv_d344l_0200)
    WHERE progname = @sy-repid.
  IF sy-subrc = 0.
    SELECT SINGLE text FROM rsmptexts INTO @DATA(lv_stat_0200)
      WHERE progname = @sy-repid AND obj_type = 'S' AND obj_code = 'STATUS_0200'.
    IF sy-subrc = 0.
      SET PF-STATUS 'STATUS_0200'.
    ENDIF.

    SELECT SINGLE text FROM rsmptexts INTO @DATA(lv_tit_0200)
      WHERE progname = @sy-repid AND obj_type = 'T' AND obj_code = 'TITLE_0200'.
    IF sy-subrc = 0.
      SET TITLEBAR 'TITLE_0200'.
    ENDIF.
  ENDIF.

  IF gs_curr_item IS INITIAL AND gt_items IS NOT INITIAL.
    READ TABLE gt_items INTO gs_curr_item INDEX gv_item_idx.
  ENDIF.

  g_scr0200-doc_type   = gs_header-doc_type.
  g_scr0200-doc_num    = gs_header-doc_num.
  g_scr0200-item_curr  = |{ gv_item_idx }|.
  g_scr0200-item_total = |{ lines( gt_items ) }|.

  IF gs_curr_item IS NOT INITIAL.
    g_scr0200-item_no    = gs_curr_item-item_no.
    g_scr0200-matnr      = gs_curr_item-matnr.
    g_scr0200-maktx      = gs_curr_item-maktx(20).
    g_scr0200-werks      = gs_header-werks.
    g_scr0200-lgort      = gs_header-lgort.
    g_scr0200-bwart      = gs_header-bwart.
    g_scr0200-target_qty = |{ gs_curr_item-target_qty DECIMALS = 3 }|.
    g_scr0200-meins      = gs_curr_item-meins.

    " Allow scanning both HU and SU across all material types
    g_scr0200-scan_lbl = 'Scan HU/SU:'.
    IF g_scr0200-status_msg IS INITIAL.
      g_scr0200-status_msg = 'Scan HU or SU barcode'.
    ENDIF.
  ENDIF.

  " Next button control: only active if requirement remains open in other items
  DATA: lv_open_req_count TYPE i VALUE 0,
        lv_has_other_open TYPE abap_bool VALUE abap_false.

  LOOP AT gt_items INTO DATA(ls_count_item) WHERE open_qty > 0.
    lv_open_req_count = lv_open_req_count + 1.
    IF ls_count_item-item_no <> gs_curr_item-item_no.
      lv_has_other_open = abap_true.
    ENDIF.
  ENDLOOP.

  DATA: lv_curr_open TYPE abap_bool.
  lv_curr_open = COND #( WHEN gs_curr_item-open_qty > 0 THEN abap_true ELSE abap_false ).

  LOOP AT SCREEN.
    IF screen-name = 'BTN_NEXT'.
      IF lv_has_other_open = abap_true.
        screen-input = '1'.
      ELSE.
        screen-input = '0'.
      ENDIF.
      MODIFY SCREEN.
    ELSEIF screen-name = 'BTN_POST' OR screen-name = 'G_SCR0200-EXIDV_SCAN' OR screen-name = 'G_SCR0200-POST_QTY'.
      IF lv_curr_open = abap_false.
        screen-input = '0'.
        MODIFY SCREEN.
      ENDIF.
    ENDIF.
  ENDLOOP.

  IF gs_hu_info-is_valid = abap_true OR gt_pending_hus IS NOT INITIAL.
    CLEAR g_scr0200-exidv_scan.
    g_scr0200-charg_disp = gs_hu_info-charg.
    IF lines( gs_hu_info-serials ) = 1.
      g_scr0200-ser_count = gs_hu_info-serials[ 1 ].
    ELSE.
      g_scr0200-ser_count = |{ lines( gs_hu_info-serials ) }|.
    ENDIF.
    g_scr0200-vltyp_disp = gs_hu_info-lgtyp.
    g_scr0200-vlpla_disp = gs_hu_info-lgpla.
    g_scr0200-lenum_disp = gs_hu_info-lenum.

    DATA: lv_su_list_str TYPE string.
    CLEAR lv_su_list_str.
    LOOP AT gt_pending_hus INTO DATA(ls_pnd_lbl).
      DATA(lv_su_short) = CONV string( COND #( WHEN ls_pnd_lbl-hu_info-lenum IS NOT INITIAL
                                               THEN ls_pnd_lbl-hu_info-lenum
                                               ELSE ls_pnd_lbl-hu_info-exidv ) ).
      SHIFT lv_su_short LEFT DELETING LEADING ' 0'.
      lv_su_list_str = COND #( WHEN lv_su_list_str IS INITIAL THEN lv_su_short
                               ELSE |{ lv_su_list_str }, { lv_su_short }| ).
    ENDLOOP.
    g_scr0200-scan_list = |{ lines( gt_pending_hus ) } SU: { lv_su_list_str }|.

    DATA: lv_calc_open     TYPE menge_d,
          lv_calc_post_qty TYPE menge_d VALUE 0.
    LOOP AT gt_pending_hus INTO DATA(ls_pnd_o).
      lv_calc_post_qty = lv_calc_post_qty + ls_pnd_o-post_qty.
    ENDLOOP.
    IF lv_calc_post_qty > gs_curr_item-open_qty.
      lv_calc_post_qty = gs_curr_item-open_qty.
    ENDIF.
    g_scr0200-post_qty = |{ lv_calc_post_qty DECIMALS = 3 }|.
    lv_calc_open = gs_curr_item-open_qty - lv_calc_post_qty.
    IF lv_calc_open < 0.
      lv_calc_open = 0.
    ENDIF.
    g_scr0200-open_qty = |{ lv_calc_open DECIMALS = 3 }|.
    SET CURSOR FIELD 'G_SCR0200-EXIDV_SCAN'.
  ELSE.
    CLEAR g_scr0200-scan_list.
    g_scr0200-open_qty = |{ gs_curr_item-open_qty DECIMALS = 3 }|.
    SET CURSOR FIELD 'G_SCR0200-EXIDV_SCAN'.
  ENDIF.
ENDMODULE.

" ====================================================================
" 3. PROCESS AFTER INPUT (PAI) MODULES
" ====================================================================
MODULE user_command_0100 INPUT.
  save_ok = sy-ucomm.
  IF save_ok IS INITIAL.
    save_ok = ok_code.
  ENDIF.
  CLEAR: ok_code, sy-ucomm.

  CASE save_ok.
    WHEN c_fcode_back OR c_fcode_exit OR c_fcode_canc.
      LEAVE PROGRAM.

    WHEN c_fcode_clear.
      CLEAR: g_scr0100-doc_num, g_scr0100-msg, g_scr0100-msg2.

    WHEN c_fcode_enter OR space OR '/00'.
      PERFORM fetch_document_data.

    WHEN OTHERS.
  ENDCASE.
ENDMODULE.

MODULE user_command_0200 INPUT.
  save_ok = sy-ucomm.
  IF save_ok IS INITIAL.
    save_ok = ok_code.
  ENDIF.
  CLEAR: ok_code, sy-ucomm.

  CASE save_ok.
    WHEN c_fcode_back OR 'BACK'.
      CLEAR: gs_hu_info, gt_pending_hus, g_scr0200.
      SET SCREEN 0100.
      LEAVE SCREEN.

    WHEN c_fcode_exit OR 'EXIT' OR c_fcode_canc OR 'CANC'.
      LEAVE PROGRAM.

    WHEN c_fcode_clear OR 'CLEA'.
      CLEAR: gs_hu_info, gt_pending_hus, g_scr0200-exidv_scan, g_scr0200-charg_disp,
             g_scr0200-ser_count, g_scr0200-vltyp_disp, g_scr0200-vlpla_disp,
             g_scr0200-lenum_disp, g_scr0200-scan_list, g_scr0200-post_qty,
             g_scr0200-status_msg, g_scr0200-status_msg2.

    WHEN c_fcode_enter OR space OR '/00'.
      " If cursor was on POST_QTY and user entered a new quantity, recalculate remaining
      GET CURSOR FIELD gv_cursor.
      IF gv_cursor = 'G_SCR0200-POST_QTY' AND gt_pending_hus IS NOT INITIAL.
        DATA: lv_u_pqty    TYPE menge_d,
              lv_u_str     TYPE string,
              lv_last_idx  TYPE i,
              lv_prev_sum  TYPE menge_d VALUE 0.
        lv_last_idx = lines( gt_pending_hus ).
        READ TABLE gt_pending_hus INTO DATA(ls_last_pnd) INDEX lv_last_idx.
        LOOP AT gt_pending_hus INTO DATA(ls_p_sum) TO lv_last_idx - 1.
          lv_prev_sum = lv_prev_sum + ls_p_sum-post_qty.
        ENDLOOP.
        lv_u_str = g_scr0200-post_qty.
        REPLACE ALL OCCURRENCES OF ',' IN lv_u_str WITH '.'.
        CONDENSE lv_u_str NO-GAPS.
        TRY.
            lv_u_pqty = lv_u_str - lv_prev_sum.
          CATCH cx_root.
            lv_u_pqty = ls_last_pnd-hu_info-menge.
        ENDTRY.
        IF lv_u_pqty <= 0.
          lv_u_pqty = ls_last_pnd-hu_info-menge.
        ENDIF.
        IF lv_u_pqty > gs_curr_item-open_qty - lv_prev_sum.
          lv_u_pqty = gs_curr_item-open_qty - lv_prev_sum.
        ENDIF.
        IF lv_u_pqty > ls_last_pnd-hu_info-menge.
          lv_u_pqty = ls_last_pnd-hu_info-menge.
        ENDIF.
        ls_last_pnd-post_qty = lv_u_pqty.
        MODIFY gt_pending_hus FROM ls_last_pnd INDEX lv_last_idx.
        DATA(lv_new_tot) = lv_prev_sum + lv_u_pqty.
        g_scr0200-post_qty = |{ lv_new_tot DECIMALS = 3 }|.
        DATA(lv_upd_open) = gs_curr_item-open_qty - lv_new_tot.
        g_scr0200-open_qty = |{ lv_upd_open DECIMALS = 3 }|.
        g_scr0200-status_msg = |Qty updated ({ lv_new_tot DECIMALS = 3 }). Press Post (F1)|.
        RETURN.
      ENDIF.

      IF g_scr0200-exidv_scan IS INITIAL.
        g_scr0200-status_msg = 'Please scan Handling Unit (HU) or SU'.
        RETURN.
      ENDIF.

      " Check if active HU or SU on screen is scanned again
      DATA: lv_ent_raw   TYPE exidv,
            lv_ent_strip TYPE exidv.
      lv_ent_raw = g_scr0200-exidv_scan.
      CONDENSE lv_ent_raw NO-GAPS.
      lv_ent_strip = lv_ent_raw.
      SHIFT lv_ent_strip LEFT DELETING LEADING ' 0'.

      IF gs_hu_info-is_valid = abap_true.
        DATA: lv_act_raw   TYPE exidv,
              lv_act_strip TYPE exidv,
              lv_act_su    TYPE exidv.
        lv_act_raw = gs_hu_info-exidv.
        CONDENSE lv_act_raw NO-GAPS.
        lv_act_strip = lv_act_raw.
        SHIFT lv_act_strip LEFT DELETING LEADING ' 0'.
        lv_act_su = gs_hu_info-lenum.
        SHIFT lv_act_su LEFT DELETING LEADING ' 0'.

        IF lv_ent_raw = lv_act_raw OR lv_ent_strip = lv_act_strip
           OR ( lv_act_su IS NOT INITIAL AND ( lv_ent_raw = gs_hu_info-lenum OR lv_ent_strip = lv_act_su ) ).
          g_scr0200-status_msg = 'HU or SU is already scan'.
          MESSAGE s000(00) WITH 'HU or SU is already scan' DISPLAY LIKE 'E'.
          RETURN.
        ENDIF.
      ENDIF.

      " User scanned barcode into the scan field -> validate it
      PERFORM validate_scanned_hu.

    WHEN c_fcode_post OR 'POST' OR 'SAVE' OR '/11'.
      PERFORM execute_posting.

    WHEN c_fcode_next OR 'NEXT'.
      " User Rule: If Requirement Qty is fulfilled then Next button should not work.
      " Only if requirement is remaining/open across other items should it work.
      DATA: lv_open_other_cnt TYPE i VALUE 0.
      LOOP AT gt_items INTO DATA(ls_chk_cnt).
        IF ls_chk_cnt-item_no <> gs_curr_item-item_no AND ls_chk_cnt-open_qty > 0.
          lv_open_other_cnt = lv_open_other_cnt + 1.
        ENDIF.
      ENDLOOP.

      IF gs_curr_item-open_qty <= 0 AND lv_open_other_cnt = 0.
        g_scr0200-status_msg = 'Requirement fulfilled. No open items.'.
      ELSEIF lv_open_other_cnt = 0.
        g_scr0200-status_msg = |Current item { gs_curr_item-item_no } is open. No other items.|.
      ELSE.
        PERFORM navigate_next_item.
        g_scr0200-status_msg = |Item { gs_curr_item-item_no } loaded.|.
      ENDIF.

    WHEN c_fcode_prev OR 'PREV'.
      PERFORM navigate_prev_item.

    WHEN c_fcode_serials OR 'SERN'.
      PERFORM display_serial_numbers.

    WHEN c_fcode_bins OR 'BINS'.
      PERFORM display_stock_bins.

    WHEN OTHERS.
  ENDCASE.
ENDMODULE.

" ====================================================================
" 4. SUBROUTINES & BUSINESS LOGIC HANDLERS
" ====================================================================
FORM fetch_document_data.
  DATA: lv_doc_type TYPE char3,
        lt_return   TYPE bapiret2_t,
        lt_scan_his TYPE zcl_rf_auto_wm_im_transfer=>tt_exidv.

  CLEAR: gs_header, gt_items, gs_curr_item, gs_hu_info, gt_scanned_hus, gt_pending_hus.
  gv_item_idx = 1.

  IF g_scr0100-lgnum IS INITIAL.
    IF g_scr0100-rad_res = 'X' AND g_scr0100-doc_num IS NOT INITIAL.
      DATA: lv_res_alpha TYPE char10.
      lv_res_alpha = |{ g_scr0100-doc_num ALPHA = IN }|.
      SELECT SINGLE werks FROM resb INTO @DATA(lv_resb_werks) WHERE rsnum = @lv_res_alpha.
      IF sy-subrc = 0 AND lv_resb_werks IS NOT INITIAL.
        SELECT SINGLE lgnum FROM t320 INTO @g_scr0100-lgnum WHERE werks = @lv_resb_werks.
      ENDIF.
    ENDIF.
  ENDIF.

  IF g_scr0100-lgnum IS INITIAL.
    g_scr0100-msg = 'Enter Warehouse Number'.
    RETURN.
  ENDIF.

  IF g_scr0100-doc_num IS INITIAL.
    g_scr0100-msg = 'Enter Reservation or TR Number'.
    RETURN.
  ENDIF.

  lv_doc_type = COND #( WHEN g_scr0100-rad_res = 'X' THEN 'RES' ELSE 'TR' ).

  go_controller->get_document_details(
    EXPORTING
      iv_lgnum       = g_scr0100-lgnum
      iv_doc_type    = lv_doc_type
      iv_doc_num     = g_scr0100-doc_num
    IMPORTING
      es_header      = gs_header
      et_items       = gt_items
      et_scanned_hus = lt_scan_his
      et_return      = lt_return
  ).

  READ TABLE lt_return INTO DATA(ls_err) WITH KEY type = 'E'.
  IF sy-subrc = 0.
    PERFORM set_screen0100_msg USING ls_err-message.
    PERFORM show_full_error USING ls_err-message.
    RETURN.
  ENDIF.

  IF gt_items IS INITIAL.
    g_scr0100-msg = |Only open { lv_doc_type } allowed. Doc is closed.|.
    MESSAGE s000(00) WITH |Only open { lv_doc_type } allowed. Doc is closed.| DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  DATA: lv_has_any_open TYPE abap_bool VALUE abap_false.
  LOOP AT gt_items INTO DATA(ls_chk_open) WHERE open_qty > 0.
    lv_has_any_open = abap_true.
    EXIT.
  ENDLOOP.
  IF lv_has_any_open = abap_false.
    g_scr0100-msg = |Only open { lv_doc_type } allowed. Doc is closed.|.
    MESSAGE s000(00) WITH |Only open { lv_doc_type } allowed. Doc is closed.| DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  READ TABLE gt_items INTO gs_curr_item INDEX gv_item_idx.
  gt_scanned_hus = lt_scan_his.

  CLEAR: g_scr0100-msg, g_scr0100-msg2.
  SET SCREEN 0200.
  LEAVE SCREEN.
ENDFORM.

FORM validate_scanned_hu.
  DATA: lt_return TYPE bapiret2_t.

  " Prevent scanning the same HU/SU multiple times in the same request
  DATA: lv_scan_in    TYPE exidv,
        lv_scan_strip TYPE exidv,
        lv_scan_pad20 TYPE exidv,
        lv_scan_pad10 TYPE char10.

  lv_scan_in = g_scr0200-exidv_scan.
  CONDENSE lv_scan_in NO-GAPS.
  lv_scan_strip = lv_scan_in.
  SHIFT lv_scan_strip LEFT DELETING LEADING ' 0'.
  lv_scan_pad20 = |{ lv_scan_strip ALPHA = IN }|.
  lv_scan_pad10 = |{ lv_scan_strip ALPHA = IN }|.

  " 1. Check if already posted for this reservation in the current session
  LOOP AT gt_scanned_hus INTO DATA(lv_done_hu).
    DATA: lv_done_raw   TYPE exidv,
          lv_done_strip TYPE exidv,
          lv_done_pad20 TYPE exidv,
          lv_done_pad10 TYPE char10.

    lv_done_raw = lv_done_hu.
    CONDENSE lv_done_raw NO-GAPS.
    lv_done_strip = lv_done_raw.
    SHIFT lv_done_strip LEFT DELETING LEADING ' 0'.
    lv_done_pad20 = |{ lv_done_strip ALPHA = IN }|.
    lv_done_pad10 = |{ lv_done_strip ALPHA = IN }|.

    IF lv_scan_in    = lv_done_raw   OR
       lv_scan_strip = lv_done_strip OR
       lv_scan_pad20 = lv_done_pad20 OR
       lv_scan_pad10 = lv_done_pad10.
      g_scr0200-status_msg = 'HU or SU is already scan'.
      MESSAGE s000(00) WITH 'HU or SU is already scan' DISPLAY LIKE 'E'.
      CLEAR: gs_hu_info, g_scr0200-charg_disp, g_scr0200-ser_count,
             g_scr0200-vltyp_disp, g_scr0200-vlpla_disp,
             g_scr0200-lenum_disp, g_scr0200-post_qty.
      g_scr0200-open_qty = |{ gs_curr_item-open_qty DECIMALS = 3 }|.
      RETURN.
    ENDIF.
  ENDLOOP.

  " 2. Check if already in pending multi-SU scan queue for this screen
  LOOP AT gt_pending_hus INTO DATA(ls_pnd_chk).
    DATA: lv_pnd_h_strip TYPE exidv,
          lv_pnd_s_strip TYPE exidv.
    lv_pnd_h_strip = ls_pnd_chk-hu_info-exidv.
    CONDENSE lv_pnd_h_strip NO-GAPS.
    SHIFT lv_pnd_h_strip LEFT DELETING LEADING ' 0'.
    lv_pnd_s_strip = ls_pnd_chk-hu_info-lenum.
    CONDENSE lv_pnd_s_strip NO-GAPS.
    SHIFT lv_pnd_s_strip LEFT DELETING LEADING ' 0'.

    IF ( lv_pnd_h_strip IS NOT INITIAL AND lv_scan_strip = lv_pnd_h_strip ) OR
       ( lv_pnd_s_strip IS NOT INITIAL AND lv_scan_strip = lv_pnd_s_strip ).
      g_scr0200-status_msg = 'HU or SU is already scan'.
      MESSAGE s000(00) WITH 'HU or SU is already scan' DISPLAY LIKE 'E'.
      CLEAR g_scr0200-exidv_scan.
      RETURN.
    ENDIF.
  ENDLOOP.

  DATA: lv_queued_qty TYPE menge_d VALUE 0,
        lv_avail_open TYPE menge_d.
  LOOP AT gt_pending_hus INTO DATA(ls_pnd_q).
    lv_queued_qty = lv_queued_qty + ls_pnd_q-post_qty.
  ENDLOOP.
  lv_avail_open = gs_curr_item-open_qty - lv_queued_qty.
  IF lv_avail_open <= 0.
    g_scr0200-status_msg = 'Req qty already scanned. Press Post (F1)'.
    MESSAGE s000(00) WITH 'Required qty already scanned. Press Post.' DISPLAY LIKE 'E'.
    CLEAR g_scr0200-exidv_scan.
    RETURN.
  ENDIF.

  CLEAR gs_hu_info.

  go_controller->validate_hu_and_stock(
    EXPORTING
      iv_lgnum   = gs_header-lgnum
      iv_exidv   = g_scr0200-exidv_scan
      iv_matnr   = gs_curr_item-matnr
      iv_werks   = gs_header-werks
      iv_lgort   = gs_header-lgort
      iv_charg   = gs_curr_item-charg
      iv_req_qty = lv_avail_open
      iv_doc_num = gs_header-doc_num
    IMPORTING
      es_hu_info = gs_hu_info
      et_return  = lt_return
  ).

  READ TABLE lt_return INTO DATA(ls_err) WITH KEY type = 'E'.
  IF sy-subrc = 0.
    PERFORM set_screen0200_msg USING ls_err-message.
    PERFORM show_full_error USING ls_err-message.
    CLEAR: gs_hu_info, g_scr0200-exidv_scan.
    RETURN.
  ENDIF.

  " 3. Extra verification: Check if resolved HU or SU was already scanned (posted or queued)
  LOOP AT gt_scanned_hus INTO DATA(lv_prev_res).
    DATA: lv_prev_res_strip TYPE exidv,
          lv_hu_res_strip   TYPE exidv,
          lv_su_res_strip   TYPE exidv.

    lv_prev_res_strip = lv_prev_res.
    CONDENSE lv_prev_res_strip NO-GAPS.
    SHIFT lv_prev_res_strip LEFT DELETING LEADING ' 0'.

    lv_hu_res_strip = gs_hu_info-exidv.
    CONDENSE lv_hu_res_strip NO-GAPS.
    SHIFT lv_hu_res_strip LEFT DELETING LEADING ' 0'.

    lv_su_res_strip = gs_hu_info-lenum.
    CONDENSE lv_su_res_strip NO-GAPS.
    SHIFT lv_su_res_strip LEFT DELETING LEADING ' 0'.

    IF ( lv_hu_res_strip IS NOT INITIAL AND lv_hu_res_strip = lv_prev_res_strip ) OR
       ( lv_su_res_strip IS NOT INITIAL AND lv_su_res_strip = lv_prev_res_strip ).
      g_scr0200-status_msg = 'HU or SU is already scan'.
      MESSAGE s000(00) WITH 'HU or SU is already scan' DISPLAY LIKE 'E'.
      CLEAR: gs_hu_info, g_scr0200-exidv_scan.
      RETURN.
    ENDIF.
  ENDLOOP.

  LOOP AT gt_pending_hus INTO DATA(ls_pnd_chk2).
    DATA: lv_p2_h TYPE exidv,
          lv_p2_s TYPE exidv.
    lv_p2_h = ls_pnd_chk2-hu_info-exidv.
    CONDENSE lv_p2_h NO-GAPS.
    SHIFT lv_p2_h LEFT DELETING LEADING ' 0'.
    lv_p2_s = ls_pnd_chk2-hu_info-lenum.
    CONDENSE lv_p2_s NO-GAPS.
    SHIFT lv_p2_s LEFT DELETING LEADING ' 0'.

    IF ( lv_hu_res_strip IS NOT INITIAL AND lv_hu_res_strip = lv_p2_h ) OR
       ( lv_su_res_strip IS NOT INITIAL AND lv_su_res_strip = lv_p2_s ).
      g_scr0200-status_msg = 'HU or SU is already scan'.
      MESSAGE s000(00) WITH 'HU or SU is already scan' DISPLAY LIKE 'E'.
      CLEAR: gs_hu_info, g_scr0200-exidv_scan.
      RETURN.
    ENDIF.
  ENDLOOP.

  g_scr0200-charg_disp = gs_hu_info-charg.
  IF lines( gs_hu_info-serials ) = 1.
    g_scr0200-ser_count = gs_hu_info-serials[ 1 ].
  ELSE.
    g_scr0200-ser_count = |{ lines( gs_hu_info-serials ) }|.
  ENDIF.
  g_scr0200-vltyp_disp = gs_hu_info-lgtyp.
  g_scr0200-vlpla_disp = gs_hu_info-lgpla.
  g_scr0200-lenum_disp = gs_hu_info-lenum.
  CLEAR g_scr0200-status_msg2.

  " Fetch Qty from selected HU, SU, or Batch, capped at remaining open quantity
  DATA: lv_fetch_qty TYPE menge_d.
  lv_fetch_qty = gs_hu_info-menge.
  IF lv_fetch_qty > lv_avail_open.
    lv_fetch_qty = lv_avail_open.
  ENDIF.

  APPEND VALUE ty_pending_hu(
    hu_info  = gs_hu_info
    post_qty = lv_fetch_qty
  ) TO gt_pending_hus.

  DATA: lv_total_pnd TYPE menge_d.
  lv_total_pnd = lv_queued_qty + lv_fetch_qty.

  " Calculate pending / remaining quantity after scan
  DATA: lv_rem_qty TYPE menge_d.
  lv_rem_qty = gs_curr_item-open_qty - lv_total_pnd.
  IF lv_rem_qty < 0.
    lv_rem_qty = 0.
  ENDIF.

  g_scr0200-open_qty = |{ lv_rem_qty DECIMALS = 3 }|.
  g_scr0200-post_qty = |{ lv_total_pnd DECIMALS = 3 }|.
  " Blank scan input field after successful validation so it is ready for next scan
  CLEAR g_scr0200-exidv_scan.

  DATA(lv_disp_id) = COND exidv( WHEN gs_hu_info-exidv IS NOT INITIAL THEN gs_hu_info-exidv ELSE gs_hu_info-lenum ).
  IF lv_disp_id IS INITIAL.
    lv_disp_id = gs_hu_info-charg.
  ENDIF.
  SHIFT lv_disp_id LEFT DELETING LEADING ' 0'.
  g_scr0200-status_msg = |SU { lv_disp_id } ({ lines( gt_pending_hus ) } scnd). Next/Post(F1)|.
ENDFORM.

FORM execute_posting.
  IF g_scr0200-exidv_scan IS NOT INITIAL.
    PERFORM validate_scanned_hu.
  ENDIF.

  IF gt_pending_hus IS INITIAL.
    g_scr0200-status_msg = 'Please scan Handling Unit (HU) or SU'.
    RETURN.
  ENDIF.

  DATA: lv_ok_cnt   TYPE i VALUE 0,
        lv_last_doc TYPE string,
        lv_last_to  TYPE tanum,
        lv_err_msg  TYPE string.

  LOOP AT gt_pending_hus INTO DATA(ls_pnd_item).
    DATA(ls_result) = go_controller->execute_single_step_posting(
      is_header   = gs_header
      is_item     = gs_curr_item
      is_hu_info  = ls_pnd_item-hu_info
      iv_post_qty = ls_pnd_item-post_qty
    ).

    IF ls_result-success = abap_true.
      lv_ok_cnt = lv_ok_cnt + 1.
      lv_last_doc = COND #(
        WHEN ls_result-mblnr IS NOT INITIAL THEN ls_result-mblnr
        WHEN ls_result-tanum IS NOT INITIAL THEN ls_result-tanum
        ELSE 'Posted'
      ).
      lv_last_to = ls_result-tanum.

      gs_curr_item-picked_qty = gs_curr_item-picked_qty + ls_pnd_item-post_qty.
      gs_curr_item-open_qty   = gs_curr_item-target_qty - gs_curr_item-picked_qty.
      MODIFY gt_items FROM gs_curr_item INDEX gv_item_idx.

      APPEND ls_pnd_item-hu_info-exidv TO gt_scanned_hus.
      DATA: lv_prog_h_strip TYPE exidv.
      lv_prog_h_strip = ls_pnd_item-hu_info-exidv.
      SHIFT lv_prog_h_strip LEFT DELETING LEADING ' 0'.
      APPEND lv_prog_h_strip TO gt_scanned_hus.
      APPEND |{ lv_prog_h_strip ALPHA = IN }| TO gt_scanned_hus.

      IF ls_pnd_item-hu_info-lenum IS NOT INITIAL AND ls_pnd_item-hu_info-lenum <> ls_pnd_item-hu_info-exidv.
        APPEND ls_pnd_item-hu_info-lenum TO gt_scanned_hus.
        DATA: lv_prog_s_strip TYPE exidv.
        lv_prog_s_strip = ls_pnd_item-hu_info-lenum.
        SHIFT lv_prog_s_strip LEFT DELETING LEADING ' 0'.
        APPEND lv_prog_s_strip TO gt_scanned_hus.
        APPEND |{ lv_prog_s_strip ALPHA = IN }| TO gt_scanned_hus.
      ENDIF.
    ELSE.
      lv_err_msg = ls_result-rf_message.
      EXIT.
    ENDIF.
  ENDLOOP.

  SORT gt_scanned_hus.
  DELETE ADJACENT DUPLICATES FROM gt_scanned_hus.

  IF lv_err_msg IS NOT INITIAL.
    " Remove already-posted entries from queue so user does not repost them
    IF lv_ok_cnt > 0.
      DELETE gt_pending_hus FROM 1 TO lv_ok_cnt.
    ENDIF.
    PERFORM set_screen0200_msg USING lv_err_msg.
    PERFORM show_full_error USING lv_err_msg.
    RETURN.
  ENDIF.

  IF gs_curr_item-open_qty <= 0.
    gs_curr_item-status = 'C'.
    MODIFY gt_items FROM gs_curr_item INDEX gv_item_idx.
  ENDIF.

  " Redirect back to Home screen (0100) after successful multi-SU transaction posting
  CLEAR: gs_header, gt_items, gs_curr_item, gs_hu_info, gt_pending_hus, g_scr0200, g_scr0100-doc_num.
  DATA(lv_done_msg) = |Posted { lv_ok_cnt } SU(s). MIGO: { lv_last_doc } / TO: { lv_last_to } Confirmed|.
  PERFORM set_screen0100_msg USING lv_done_msg.
  MESSAGE s000(00) WITH |Posted { lv_ok_cnt } SU(s)! MIGO: { lv_last_doc } TO: { lv_last_to } confirmed.|.
  SET SCREEN 0100.
  LEAVE SCREEN.
ENDFORM.

FORM navigate_next_item.
  DATA(lv_total) = lines( gt_items ).

  DO lv_total TIMES.
    gv_item_idx = gv_item_idx + 1.
    IF gv_item_idx > lv_total.
      gv_item_idx = 1.
    ENDIF.

    READ TABLE gt_items INTO gs_curr_item INDEX gv_item_idx.
    IF gs_curr_item-open_qty > 0.
      CLEAR: gs_hu_info, gt_pending_hus, g_scr0200-exidv_scan, g_scr0200-charg_disp,
             g_scr0200-ser_count, g_scr0200-vltyp_disp, g_scr0200-vlpla_disp,
             g_scr0200-lenum_disp, g_scr0200-post_qty.
      RETURN.
    ENDIF.
  ENDDO.

  g_scr0200-status_msg = 'All items fully transferred!'.
ENDFORM.

FORM navigate_prev_item.
  DATA(lv_total) = lines( gt_items ).
  gv_item_idx = gv_item_idx - 1.
  IF gv_item_idx < 1.
    gv_item_idx = lv_total.
  ENDIF.

  READ TABLE gt_items INTO gs_curr_item INDEX gv_item_idx.
  CLEAR: gs_hu_info, gt_pending_hus, g_scr0200-exidv_scan, g_scr0200-charg_disp,
         g_scr0200-ser_count, g_scr0200-vltyp_disp, g_scr0200-vlpla_disp,
         g_scr0200-lenum_disp, g_scr0200-post_qty.
  g_scr0200-status_msg = |Item { gs_curr_item-item_no } loaded.|.
ENDFORM.

FORM display_serial_numbers.
  IF gs_hu_info IS INITIAL OR gs_hu_info-serials IS INITIAL.
    g_scr0200-status_msg = 'No serial numbers in HU'.
    RETURN.
  ENDIF.

  DATA: lv_preview TYPE string.
  LOOP AT gs_hu_info-serials INTO DATA(lv_sn) TO 3.
    lv_preview = |{ lv_preview } { lv_sn }|.
  ENDLOOP.

  g_scr0200-status_msg = |SN({ lines( gs_hu_info-serials ) }):{ lv_preview }|.
ENDFORM.

FORM display_stock_bins.
  SELECT lgtyp, lgpla, verme, meins
    FROM lqua
    INTO TABLE @DATA(lt_bins)
    UP TO 5 ROWS
    WHERE lgnum = @gs_header-lgnum
      AND matnr = @gs_curr_item-matnr
      AND verme > 0
      AND skzua = @space
      AND skzue = @space
    ORDER BY verme DESCENDING.

  IF sy-subrc = 0 AND lt_bins IS NOT INITIAL.
    DATA(ls_first) = lt_bins[ 1 ].
    g_scr0200-status_msg = |Avail: { ls_first-lgtyp }/{ ls_first-lgpla } ({ ls_first-verme } { ls_first-meins })|.
  ELSE.
    g_scr0200-status_msg = 'No available stock found in WM bins'.
  ENDIF.
ENDFORM.

FORM show_full_error USING iv_msg TYPE clike.
  DATA: lv_str TYPE string,
        lv_v1  TYPE symsgv,
        lv_v2  TYPE symsgv,
        lv_v3  TYPE symsgv,
        lv_v4  TYPE symsgv,
        lv_len TYPE i.
  lv_str = iv_msg.
  lv_len = strlen( lv_str ).
  IF lv_len > 0.
    lv_v1 = lv_str.
  ENDIF.
  IF lv_len > 50.
    lv_v2 = lv_str+50.
  ENDIF.
  IF lv_len > 100.
    lv_v3 = lv_str+100.
  ENDIF.
  IF lv_len > 150.
    lv_v4 = lv_str+150.
  ENDIF.
  MESSAGE s000(00) WITH lv_v1 lv_v2 lv_v3 lv_v4 DISPLAY LIKE 'E'.
ENDFORM.

FORM set_screen0100_msg USING iv_msg TYPE clike.
  DATA: lv_str TYPE string,
        lv_len TYPE i.
  CLEAR: g_scr0100-msg, g_scr0100-msg2.
  lv_str = iv_msg.
  lv_len = strlen( lv_str ).
  IF lv_len > 0.
    g_scr0100-msg = lv_str.
  ENDIF.
  IF lv_len > 76.
    g_scr0100-msg2 = lv_str+76.
  ENDIF.
ENDFORM.

FORM set_screen0200_msg USING iv_msg TYPE clike.
  DATA: lv_str TYPE string,
        lv_len TYPE i.
  CLEAR: g_scr0200-status_msg, g_scr0200-status_msg2.
  lv_str = iv_msg.
  lv_len = strlen( lv_str ).
  IF lv_len > 0.
    g_scr0200-status_msg = lv_str.
  ENDIF.
  IF lv_len > 76.
    g_scr0200-status_msg2 = lv_str+76.
  ENDIF.
ENDFORM.
