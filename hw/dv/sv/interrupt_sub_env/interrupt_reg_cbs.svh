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
    uvm_reg_field test_field;
  } field_triple_t;

  // A pair of booleans that give a before/after look at a boolean value
  typedef struct {
    bit old_value;
    bit new_value;
  } bool_delta_t;

  // A map from field to the triple of fields relating to that interrupt
  local field_triple_t m_field_to_triple[uvm_reg_field];

  // A map from intr_test fields to any pending write to the field. This will hold the value being
  // written to the field, together with the value it had when the write started.
  local bool_delta_t m_field_to_pending_write[uvm_reg_field];

  // The interrupt predictor and coverage collector whose functions this class calls as part of
  // post_predict and post_write. Set these by calling link_components() in build_phase.
  local interrupt_predictor m_predictor;
  local interrupt_cov       m_cov;

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Set the INTR_ENABLE, INTR_STATE and INTR_TEST registers that this callbacks object should
  // track. Call this from the predictor's build_phase.
  extern function void set_regs(uvm_reg intr_enable, uvm_reg intr_state, uvm_reg intr_test);

  // Set the predictor whose functions get called by this class as part of post_predict, and the
  // scoreboard (used to track coverage of INTR_TEST). Note that cov might be null (which just means
  // that coverage isn't enabled).
  //
  // Call this in build_phase.
  extern function void link_components(interrupt_predictor predictor,
                                       interrupt_cov       cov);

  // Callback from uvm_reg_cbs, which runs at the start of a frontdoor write (through the register
  // layer) to one of the tracked registers.
  extern task pre_write(uvm_reg_item rw);

  // Callback from uvm_reg_cbs, which runs at the end of a frontdoor write (through the register
  // layer) to one of the tracked registers.
  extern task post_write(uvm_reg_item rw);

  // Callback from uvm_reg_cbs, which runs as part of a UVM_PREDICT_READ or UVM_PREDICT_WRITE
  // prediction of one of the tracked registers.
  extern function void post_predict(input uvm_reg_field  fld,
                                    input uvm_reg_data_t previous,
                                    inout uvm_reg_data_t value,
                                    input uvm_predict_e  kind,
                                    input uvm_path_e     path,
                                    input uvm_reg_map    map);

  // Internal function that updates the callbacks by adding the INTR_ENABLE and INTR_STATE fields
  extern local function void add_interrupt(uvm_reg_field enable_field,
                                           uvm_reg       intr_state,
                                           uvm_reg       intr_test);

  // Get the field_triple_t associated with a field. The caller_ctxt string gives a name to use for
  // the caller in error messages.
  extern local function void get_triple(input uvm_reg_field fld,
                                        ref field_triple_t  triple,
                                        input string        caller_ctxt);

  // Check whether this uvm_reg_item is is accessing an INTR_TEST field. If not, return 0. If so,
  // return 1 and write the triple for the interrupt to triple. The caller_ctxt string gives a name
  // to use for the caller in error messages.
  //
  // Note: This function is only called from pre_write / post_write, which expect to be attached to
  // fields (not registers), and only attached to fields that have an associated triple.
  extern local function bit filter_intr_test_fields(input uvm_reg_item rw,
                                                    ref field_triple_t triple,
                                                    input string       caller_ctxt);
endclass

function interrupt_reg_cbs::new(string name="");
  super.new(name);
endfunction

function void interrupt_reg_cbs::do_print(uvm_printer printer);
  super.do_print(printer);
  foreach (m_field_to_triple[fld]) begin
    printer.print_generic($sformatf("m_field_to_triple[%0s]", fld.get_name()),
                          "field_triple_t",
                          0,
                          $sformatf("{enable_field: %0s, state_field: %0s, test_field: %0s}",
                                    m_field_to_triple[fld].enable_field.get_full_name(),
                                    m_field_to_triple[fld].state_field.get_full_name(),
                                    m_field_to_triple[fld].test_field.get_full_name()));
  end
endfunction

function void interrupt_reg_cbs::set_regs(uvm_reg intr_enable,
                                          uvm_reg intr_state,
                                          uvm_reg intr_test);
  uvm_reg_field enable_fields[$];

  if (m_field_to_triple.size()) begin
    `uvm_fatal("cfg", "Cannot set regs a second time.")
  end

  intr_enable.get_fields(enable_fields);
  foreach (enable_fields[i]) begin
    add_interrupt(enable_fields[i], intr_state, intr_test);
  end
endfunction

function void interrupt_reg_cbs::link_components(interrupt_predictor predictor,
                                                 interrupt_cov       cov);
  if (m_predictor != null || m_cov != null) begin
    `uvm_fatal("cfg", "m_predictor or m_cov has already been set.")
  end

  m_predictor = predictor;
  m_cov       = cov;
endfunction

task interrupt_reg_cbs::pre_write(uvm_reg_item rw);
  field_triple_t triple;

  // We only bother tracking pre_write / post_write if we're tracking coverage.
  if (m_cov == null) return;

  // Is this a write to INTR_TEST?
  if (!filter_intr_test_fields(rw, triple, "pre_write")) return;

  // This is a write to a field of INTR_TEST. Store the pending write to m_pending_writes. If the
  // write completes then we will see it again in post_write.
  //
  // Note that the write might not complete (because there might be a reset). This means we can't
  // push things to a queue here and pop them on in post_write. Since multiple front-door writes can
  // be active at once, this means it's possible to lose items. This is only going to be used for
  // coverage tracking, so that's ok: it's just important to make sure that no extra ones get added.
  m_field_to_pending_write[triple.test_field] = '{
    old_value: triple.state_field.get_mirrored_value(),
    new_value: rw.value[0][0]
  };
endtask

task interrupt_reg_cbs::post_write(uvm_reg_item rw);
  bool_delta_t   pending_write;
  field_triple_t triple;

  // We only bother tracking pre_write / post_write if we're tracking coverage.
  if (m_cov == null) return;

  // Is this a write to INTR_TEST?
  if (!filter_intr_test_fields(rw, triple, "post_write")) return;

  // If so, we normally expect there to be a matching entry in m_field_to_pending_write, but it's
  // possible that there isn't one (because we don't have a queue of pending writes, the sequence
  // "start write A; start write B; finish write A; finish write B", wouldn't see a pending write in
  // the second post_write). This means that we've already collected coverage for write B (and
  // forgotten about write A). We can't really fix that here.
  if (!m_field_to_pending_write.exists(triple.test_field)) return;

  // Pop the entry from the map.
  pending_write = m_field_to_pending_write[triple.test_field];
  m_field_to_pending_write.delete(triple.test_field);

  // Did the operation succeed? (Practically speaking, all completing writes suceed in OpenTitan,
  // but that's a bit dubious and might change in the future)
  if (rw.status != UVM_IS_OK) return;

  // Tell the coverage collector about the write
  m_cov.sample_intr_test_write(triple.test_field.get_name(),
                               pending_write.new_value,
                               pending_write.old_value);
endtask

function void interrupt_reg_cbs::post_predict(input uvm_reg_field fld,
                                              input uvm_reg_data_t previous,
                                              inout uvm_reg_data_t value,
                                              input uvm_predict_e kind,
                                              input uvm_path_e path,
                                              input uvm_reg_map map);
  field_triple_t triple;

  if (m_predictor == null) `uvm_fatal("no_predictor", "m_predictor has not been set.")
  if (!m_field_to_triple.exists(fld)) begin
    `uvm_fatal("triple",
               $sformatf("post_predict for field %0s, which has no associated triple.",
                         fld.get_full_name()))
  end
  get_triple(fld, triple, "post_predict");

  if (value != previous) begin
    int unsigned idx = triple.state_field.get_lsb_pos();

    if (fld == triple.state_field) begin
      // How can this code be reached?
      //
      // kind=UVM_PREDICT_READ:
      //
      //  - We have just observed a genuine read of INTR_STATE. Update the tracked interrupt state
      //    accordingly.
      //
      //  - There has been a write to INTR_TEST. The code in dv_base_reg_field generates a fake
      //    register read prediction of INTR_STATE, which will arrive here. This is how dv_base_reg
      //    allows prediction of interrupt registers.
      //
      // kind=UVM_PREDICT_WRITE:
      //
      //  - For Event interrupts, INTR_STATE is W1C. A write to clear a bit will be seen here (with
      //    previous && !value) and we want to update the tracked state accordingly.
      //
      //  - For Status interrupts, INTR_STATE is RO. For writes, value will always equal previous,
      //    so this line won't run.
      //
      // Note that direct updates to state predictions are also possible from the environment. These
      // will be done by calling interrupt_env::direct_set_interrupt (and will have the same effect
      // as this line).
      m_predictor.set_interrupt_state(idx, value);
    end else if (fld == triple.enable_field) begin
      m_predictor.change_interrupt_enable(idx, value);
    end else begin
      `uvm_fatal("triple",
                 $sformatf("post_predict for field %0s got triple that doesn't contain it.",
                           fld.get_full_name()))
    end
  end
endfunction

function void interrupt_reg_cbs::add_interrupt(uvm_reg_field enable_field,
                                               uvm_reg       intr_state,
                                               uvm_reg       intr_test);
  string intr_name = enable_field.get_name();

  field_triple_t triple;
  triple.enable_field = enable_field;
  triple.state_field = intr_state.get_field_by_name(intr_name);
  triple.test_field = intr_test.get_field_by_name(intr_name);

  if (triple.state_field == null) begin
    `uvm_fatal("no_field",
               $sformatf("Cannot find a field in %0s called %0s.",
                         intr_state.get_full_name(), intr_name))
  end
  if (triple.test_field == null) begin
    `uvm_fatal("no_field",
               $sformatf("Cannot find a field in %0s called %0s.",
                         intr_test.get_full_name(), intr_name))
  end

  m_field_to_triple[triple.enable_field] = triple;
  m_field_to_triple[triple.state_field] = triple;
  m_field_to_triple[triple.test_field] = triple;

  uvm_reg_field_cb::add(triple.enable_field, this);
  uvm_reg_field_cb::add(triple.state_field, this);
  uvm_reg_field_cb::add(triple.test_field, this);
endfunction

function void interrupt_reg_cbs::get_triple(input uvm_reg_field fld,
                                            ref field_triple_t  triple,
                                            input string        caller_ctxt);
  if (!m_field_to_triple.exists(fld)) begin
    `uvm_fatal("triple",
               $sformatf("In %0s for field %0s, there is no associated triple.",
                         caller_ctxt, fld.get_full_name()))
  end
  triple = m_field_to_triple[fld];
endfunction

function bit interrupt_reg_cbs::filter_intr_test_fields(input uvm_reg_item rw,
                                                        ref field_triple_t triple,
                                                        input string       caller_ctxt);
  uvm_reg_field fld;

  // Check that rw.element is indeed a uvm_reg_field: we should only have attached these callbacks
  // to fields anyway.
  if (!$cast(fld, rw.element)) begin
    `uvm_fatal("not_field", $sformatf("rw.element in %0s is not a uvm_reg_field.", caller_ctxt))
  end

  // We only want to track to fields of the INTR_TEST registers. Look up the triple associated with
  // the field (there should be one) and then check to see whether fld is the INTR_TEST of that
  // triple.
  get_triple(fld, triple, caller_ctxt);

  return (fld == triple.test_field);
endfunction
