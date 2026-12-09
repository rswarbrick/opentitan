// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_predictor extends uvm_component;
  `uvm_component_utils(interrupt_predictor)

  // An analysis port for predicted interrupt wire events
  uvm_analysis_port #(interrupt_pred_item) m_ap;

  // Configuration for the predictor. Set this as "cfg" through uvm_config_db or by calling set_cfg
  // before build_phase runs.
  local interrupt_predictor_cfg m_cfg;

  // The bits of interrupt state that are predicted by this predictor
  local bit [MaxNumInterrupts-1:0] m_tracked_mask;

  // The current best prediction of the interrupt state (INTR_STATE). This might be more up-to-date
  // than the prediction maintained by the register layer because it is more able to be updated by
  // hardware events.
  //
  // It might also be a subset of the bits in the INTR_STATE register. Call get_tracked_mask() for
  // the mask of bits that are being tracked.
  local bit [MaxNumInterrupts-1:0] m_predicted_state;

  // A set of register callbacks that are attached to the fields of INTR_STATE and INTR_ENABLE
  local interrupt_reg_cbs m_cbs;

  extern function new(string name, uvm_component parent);
  extern function void do_print(uvm_printer printer);
  extern function void build_phase(uvm_phase phase);

  // Explicitly provide a cfg object to configure the component. If this isn't called, it will be
  // looked up in build_phase.
  extern function void set_cfg(interrupt_predictor_cfg cfg);

  // Get the mask of the bits that are being predicted
  extern function bit [MaxNumInterrupts-1:0] get_tracked_mask();

  // Calculate a prediction of the INTR_STATE register. Note that some bits of the register might
  // not be predicted (and will be zero in the result): call get_tracked_mask() for the mask of the
  // bits that are.
  extern function bit [MaxNumInterrupts-1:0] get_state_prediction();

  // Set the value of the state that an interrupt tracks
  extern function void set_interrupt_state(int unsigned idx, bit value);

  // Set a new value of the enable field for a tracked interrupt
  extern function void change_interrupt_enable(int unsigned idx, bit value);
endclass

function interrupt_predictor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction

function void interrupt_predictor::do_print(uvm_printer printer);
  super.do_print(printer);
  printer.print_object("m_cfg", m_cfg);
  printer.print_field("m_tracked_mask", m_tracked_mask, MaxNumInterrupts, UVM_HEX);
  printer.print_field("m_predicted_state", m_predicted_state, MaxNumInterrupts, UVM_HEX);
  printer.print_object("m_cbs", m_cbs);
endfunction

function void interrupt_predictor::build_phase(uvm_phase phase);
  interrupt_predictor_cfg::interrupt_desc_t descs[$];

  super.build_phase(phase);

  if (m_cfg == null &&
      !uvm_config_db#(interrupt_predictor_cfg)::get(this, "", "cfg", m_cfg)) begin
    `uvm_fatal("cfg", "Failed to get cfg from uvm_config_db")
  end

  m_cfg.get_tracked(descs);
  foreach (descs[i]) begin
    int unsigned idx = descs[i].state_field.get_lsb_pos();

    if (idx >= MaxNumInterrupts) begin
      `uvm_fatal("cfg",
                 $sformatf("Cannot define an interrupt at index %0d: MaxNumInterrupts=%0d.",
                           idx, MaxNumInterrupts))
    end

    m_tracked_mask[idx] = 1;
  end

  m_ap = new("m_ap", this);

  m_cbs = interrupt_reg_cbs::type_id::create("m_cbs");
  m_cbs.set_predictor(this);
  m_cbs.set_regs(m_cfg.get_intr_enable(), m_cfg.get_intr_state());
endfunction

function void interrupt_predictor::set_cfg(interrupt_predictor_cfg cfg);
  if (m_cfg != null) `uvm_fatal("cfg", "Already have a cfg object.")
  if (cfg == null) `uvm_fatal("cfg", "Cannot set a null cfg object.")
  m_cfg = cfg;
endfunction

function bit [MaxNumInterrupts-1:0] interrupt_predictor::get_tracked_mask();
  return m_tracked_mask;
endfunction

function bit [MaxNumInterrupts-1:0] interrupt_predictor::get_state_prediction();
  return m_predicted_state;
endfunction

function void interrupt_predictor::set_interrupt_state(int unsigned idx, bit value);
  interrupt_predictor_cfg::interrupt_desc_t desc = m_cfg.get_interrupt(idx);
  bit old_pred = m_predicted_state[idx];
  bit enabled = desc.enable_field.get_mirrored_value();
  bit maybe_disabled = desc.enable_field.get_parent().is_busy();

  m_predicted_state[idx] = value;

  if ((value ^ old_pred) && (enabled | maybe_disabled)) begin
    interrupt_base_seq_item item;

    if (desc.intr_type == StatusInterrupt) begin
      // We always predict an item for change of state in an enabled status interrupt
      interrupt_status_seq_item st_item;
      st_item = interrupt_status_seq_item::type_id::create("st_item");
      st_item.m_state = value;
      item = st_item;
    end else begin
      // We predict an item for an event interrupt if value is true
      if (value) begin
        item = interrupt_event_seq_item::type_id::create("item");
      end
    end

    // If item is not null, it is something we think might happen. Wrap it in an interrupt_pred_item
    // and write it to m_ap.
    if (item != null) begin
      interrupt_pred_item pred_item = interrupt_pred_item::type_id::create("pred_item");
      pred_item.m_maybe_disabled = maybe_disabled;
      pred_item.m_item = item;
      m_ap.write(pred_item);
    end
  end
endfunction

function void interrupt_predictor::change_interrupt_enable(int unsigned idx, bit value);
  interrupt_predictor_cfg::interrupt_desc_t desc = m_cfg.get_interrupt(idx);

  // We don't expect any immediate effect of enabling an event interrupt
  if (desc.intr_type == EventInterrupt) return;

  // We expect an effect of changing whether a status interrupt is enabled iff its current state is
  // high.
  if (m_predicted_state[idx]) begin
    interrupt_status_seq_item item = interrupt_status_seq_item::type_id::create("item");
    interrupt_pred_item pred_item = interrupt_pred_item::type_id::create("pred_item");

    pred_item.m_maybe_disabled = 0;
    pred_item.m_item = item;
    m_ap.write(pred_item);
  end
endfunction
