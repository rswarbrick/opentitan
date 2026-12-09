// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// A set of callbacks that can be attached to INTR_ENABLE and INTR_STATE
//
// The predictor instantiates this by calling set_regs() with those two registers as part of its
// build_phase. The only implemented callback is post_predict
//
//   - When an interrupt's value is updated in INTR_STATE, it is passed to the predictor with
//     set_interrupt_state as a prediction of the current state of the interrupt.
//
//   - When an interrupt's enable flag is changed in INTR_ENABLE, this is passed to the predictor
//     with changed_interrupt_enable (it might imply a prediction of a change in the interrupt
//     wires).
//
// Note that these callbacks *don't* track the INTR_TEST register. This is because it is write-only,
// so there is no prediction update caused by a write to the register. To work around this,
// dv_base_reg_field::do_predict has a special case for INTR_TEST, which works by faking a
// UVM_PREDICT_READ prediction of the INTR_STATE register. That prediction will come back to this
// class and be acted upon.

class interrupt_reg_cbs extends uvm_reg_cbs;
  `uvm_object_utils(interrupt_reg_cbs)

  // An INTR_ENABLE / INTR_STATE pair of fields for an interrupt
  typedef struct {
    uvm_reg_field enable_field;
    uvm_reg_field state_field;
  } field_pair_t;

  // A map from field to the pair of fields relating to that interrupt
  local field_pair_t m_field_to_pair[uvm_reg_field];

  // The interrupt predictor whose functions this class calls as part of post_predict. Set this by
  // calling set_predictor() in build_phase.
  local interrupt_predictor m_predictor;

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Set the INTR_ENABLE and INTR_STATE registers that this callbacks object should track. Call this
  // from the predictor's build_phase.
  extern function void set_regs(uvm_reg intr_enable, uvm_reg intr_state);

  // Set the predictor whose functions get called by this class as part of post_predict. Call this
  // in build_phase.
  extern function void set_predictor(interrupt_predictor predictor);

  // Callback from uvm_reg_cbs, which runs as part of a UVM_PREDICT_READ or UVM_PREDICT_WRITE
  // prediction of one of the tracked registers.
  extern function void post_predict(input uvm_reg_field  fld,
                                    input uvm_reg_data_t previous,
                                    inout uvm_reg_data_t value,
                                    input uvm_predict_e  kind,
                                    input uvm_path_e     path,
                                    input uvm_reg_map    map);

  // Internal function that updates the callbacks by adding the INTR_ENABLE and INTR_STATE fields
  extern local function void add_interrupt(uvm_reg_field enable_field, uvm_reg intr_state);
endclass

function interrupt_reg_cbs::new(string name="");
  super.new(name);
endfunction

function void interrupt_reg_cbs::do_print(uvm_printer printer);
  super.do_print(printer);
  foreach (m_field_to_pair[fld]) begin
    printer.print_generic($sformatf("m_field_to_pair[%0s]", fld.get_name()),
                          "field_pair_t",
                          0,
                          $sformatf("{enable_field: %0s, state_field: %0s}",
                                    m_field_to_pair[fld].enable_field.get_full_name(),
                                    m_field_to_pair[fld].state_field.get_full_name()));
  end
endfunction

function void interrupt_reg_cbs::set_regs(uvm_reg intr_enable, uvm_reg intr_state);
  uvm_reg_field enable_fields[$];

  if (m_field_to_pair.size()) begin
    `uvm_fatal("cfg", "Cannot set regs a second time.")
  end

  intr_enable.get_fields(enable_fields);
  foreach (enable_fields[i]) begin
    add_interrupt(enable_fields[i], intr_state);
  end
endfunction

function void interrupt_reg_cbs::set_predictor(interrupt_predictor predictor);
  if (m_predictor) `uvm_fatal("reset_predictor", "m_predictor has already been set.")
  m_predictor = predictor;
endfunction

function void interrupt_reg_cbs::post_predict(input uvm_reg_field fld,
                                              input uvm_reg_data_t previous,
                                              inout uvm_reg_data_t value,
                                              input uvm_predict_e kind,
                                              input uvm_path_e path,
                                              input uvm_reg_map map);
  field_pair_t pair;

  if (m_predictor == null) `uvm_fatal("no_predictor", "m_predictor has not been set.")
  if (!m_field_to_pair.exists(fld)) begin
    `uvm_fatal("pair",
               $sformatf("post_predict for field %0s, which has no associated pair.",
                         fld.get_full_name()))
  end
  pair = m_field_to_pair[fld];

  if (value != previous) begin
    int unsigned idx = pair.state_field.get_lsb_pos();

    if (fld == pair.state_field) begin
      // INTR_STATE is read-only, so post_predict from the register predictor is only really
      // informative for a read (a write would just tell us the value that the predictor thinks is
      // currently in the register: which may or may not be correct!)
      //
      // Note that fake UVM_PREDICT_READ predictions are fabricated by dv_base_reg_field when it
      // sees a write to INTR_TEST (setting or clearing the register state).
      if (kind == UVM_PREDICT_READ) begin
        m_predictor.set_interrupt_state(idx, value);
      end
    end else if (fld == pair.enable_field) begin
      m_predictor.change_interrupt_enable(idx, value);
    end else begin
      `uvm_fatal("pair",
                 $sformatf("post_predict for field %0s got pair that doesn't contain it.",
                           fld.get_full_name()))
    end
  end
endfunction

function void interrupt_reg_cbs::add_interrupt(uvm_reg_field enable_field, uvm_reg intr_state);
  string intr_name = enable_field.get_name();

  field_pair_t pair;
  pair.enable_field = enable_field;
  pair.state_field = intr_state.get_field_by_name(intr_name);

  if (pair.state_field == null) begin
    `uvm_fatal("no_field",
               $sformatf("Cannot find a field in %0s called %0s.",
                         intr_state.get_full_name(), intr_name))
  end

  m_field_to_pair[pair.enable_field] = pair;
  m_field_to_pair[pair.state_field] = pair;

  uvm_reg_field_cb::add(pair.enable_field, this);
  uvm_reg_field_cb::add(pair.state_field, this);
endfunction
