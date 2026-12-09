// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_predictor extends uvm_component;
  `uvm_component_utils(interrupt_predictor)

  // An analysis port for predicted interrupt wire events
  uvm_analysis_port #(interrupt_pred_item) m_analysis_port;

  // An implementation port for resets seen by the agent
  uvm_analysis_imp_reset #(reset_edge_item, interrupt_predictor) m_reset_imp;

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

  // A coverage collector to which we report changes of interrupt state when an interrupt is not
  // enabled. Set this with set_cov().
  local interrupt_cov m_cov;

  extern function new(string name, uvm_component parent);
  extern function void do_print(uvm_printer printer);
  extern function void build_phase(uvm_phase phase);

  // Explicitly provide a cfg object to configure the component. If this isn't called, it will be
  // looked up in build_phase.
  extern function void set_cfg(interrupt_predictor_cfg cfg);

  // Provide a coverage collector to be informed of events that cause changes of interrupt state but
  // where the interrupt line is not enabled.
  //
  // This should be called before run_phase if coverage is enabled.
  extern function void set_cov(interrupt_cov cov);

  // Write method for m_reset_imp
  extern function void write_reset(reset_edge_item item);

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

  m_analysis_port = new("m_analysis_port", this);
  m_reset_imp = new("m_reset_imp", this);
endfunction

function void interrupt_predictor::set_cfg(interrupt_predictor_cfg cfg);
  if (m_cfg != null) `uvm_fatal("cfg", "Already have a cfg object.")
  if (cfg == null) `uvm_fatal("cfg", "Cannot set a null cfg object.")
  m_cfg = cfg;
endfunction

function void interrupt_predictor::set_cov(interrupt_cov cov);
  m_cov = cov;
endfunction

function void interrupt_predictor::write_reset(reset_edge_item item);
  // If this is the *end* of a reset, there's nothing to do.
  if (item.m_new_state) return;

  m_predicted_state = '0;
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

  if (value ^ old_pred) begin
    interrupt_base_seq_item item;

    if (enabled | maybe_disabled) begin
      if (desc.interrupt_type == StatusInterrupt) begin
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

      // If item is not null, it is something we think might happen. Set m_idx then wrap it in an
      // interrupt_pred_item and write it to m_analysis_port.
      if (item != null) begin
        interrupt_pred_item pred_item;

        item.m_idx = idx;

        pred_item = interrupt_pred_item::type_id::create("pred_item");
        pred_item.m_maybe_disabled = maybe_disabled;
        pred_item.m_item = item;
        m_analysis_port.write(pred_item);
      end
    end else begin
      // The interrupt is known to be disabled, so the scoreboard won't see the interrupt wire
      // change.
      //
      // We want to report the squashed wire change if it would have been visible when the interrupt
      // was enabled. This is true if this is a Status interrupt with either value or if this is an
      // Event interrupt and value=1.
      if (m_cov != null) begin
        bit squashed_change = (desc.interrupt_type == StatusInterrupt || value);
        if (squashed_change) m_cov.sample_interrupt(idx, value, 0);
      end
    end
  end
endfunction

function void interrupt_predictor::change_interrupt_enable(int unsigned idx, bit value);
  interrupt_predictor_cfg::interrupt_desc_t desc = m_cfg.get_interrupt(idx);

  // We don't expect any immediate effect of enabling an event interrupt
  if (desc.interrupt_type == EventInterrupt) return;

  // We expect an effect of changing whether a status interrupt is enabled iff its current state is
  // high. If so, the new state of the interrupt line will be the value of the interrupt enable.
  if (m_predicted_state[idx]) begin
    interrupt_status_seq_item item = interrupt_status_seq_item::type_id::create("item");
    interrupt_pred_item pred_item = interrupt_pred_item::type_id::create("pred_item");

    item.m_idx   = idx;
    item.m_state = value;

    pred_item.m_maybe_disabled = 0;
    pred_item.m_item         = item;

    m_analysis_port.write(pred_item);
  end
endfunction
