// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Configuration class for interrupt_predictor

class interrupt_predictor_cfg extends uvm_object;
  `uvm_object_utils(interrupt_predictor_cfg)

  typedef struct {
    // The name of the interrupt (mostly useful for debugging)
    string           name;

    // The field used to see the interrupt enable
    uvm_reg_field    enable_field;

    // The field used to see the interrupt state
    uvm_reg_field    state_field;

    // Is this an Event or a Status interrupt?
    interrupt_type_e interrupt_type;
  } interrupt_desc_t;

  // The set tracked interrupt lines, indexed by the lsb of state_field.
  local interrupt_desc_t m_interrupts[int unsigned];

  // A handle to the INTR_ENABLE register (set with set_registers)
  local uvm_reg m_intr_enable;

  // A handle to the INTR_STATE register (set with set_registers)
  local uvm_reg m_intr_state;

  extern function new(string name="");
  extern function void do_print(uvm_printer printer);

  // Set up the registers that are used to configure the predictor
  extern function void set_registers(uvm_reg intr_enable, uvm_reg intr_state);

  // Configure the interrupt at idx for the predictor with an event/status type.
  //
  // Call this for each interrupt before interrupt_predictor::build_phase calls set_registers.
  extern function void define_interrupt(int unsigned     idx,
                                        string           name,
                                        interrupt_type_e interrupt_type);

  // Get the interrupt at idx, which is assumed to be tracked
  extern function interrupt_desc_t get_interrupt(int unsigned idx);

  // Write descriptions of the tracked interrupts to descs
  extern function void get_tracked(output interrupt_desc_t descs[$]);

  // Get the INTR_ENABLE register that is being tracked (and was set with set_registers)
  extern function uvm_reg get_intr_enable();

  // Get the INTR_STATE register that is being tracked (and was set with set_registers)
  extern function uvm_reg get_intr_state();

  // Extract details of an interrupt from enable_field and m_intr_state, then register that
  // interrupt with m_interrupts.
  extern local function void extract_interrupt(uvm_reg_field enable_field);

  // Render the description that configures an interrupt to a string
  extern local function string format_desc(interrupt_desc_t desc);
endclass

function interrupt_predictor_cfg::new(string name="");
  super.new(name);
endfunction

function void interrupt_predictor_cfg::do_print(uvm_printer printer);
  super.do_print(printer);
  foreach (m_interrupts[i]) begin
    if (uvm_report_enabled(UVM_FULL, UVM_INFO, "config")) begin
      printer.print_generic($sformatf("m_interrupts[%0d]", i),
                            "interrupt_desc_t",
                            0,
                            format_desc(m_interrupts[i]));
    end
  end
endfunction

function void interrupt_predictor_cfg::set_registers(uvm_reg intr_enable, uvm_reg intr_state);
  uvm_reg_field enable_fields[$];

  if (m_intr_enable != null || m_intr_state != null) begin
    `uvm_fatal("double_init", "Have already set enable and state registers.")
  end

  m_intr_enable = intr_enable;
  m_intr_state  = intr_state;

  intr_enable.get_fields(enable_fields);
  foreach (enable_fields[i]) extract_interrupt(enable_fields[i]);

  // At this point, we should have completed all the descriptions in m_interrupts. Make sure there
  // aren't any missing fields.
  foreach (m_interrupts[i]) begin
    if (m_interrupts[i].enable_field == null || m_interrupts[i].state_field == null) begin
      `uvm_fatal("cfg",
                 $sformatf({"Descriptor in m_interrupts doesn't have its fields. ",
                            "m_interrupts[%0d] = %0s."},
                           i, format_desc(m_interrupts[i])))
    end
  end
endfunction

function void interrupt_predictor_cfg::define_interrupt(int unsigned     idx,
                                                        string           name,
                                                        interrupt_type_e interrupt_type);
  if (m_interrupts.exists(idx)) begin
    `uvm_fatal("repeat_idx", $sformatf("m_interrupts already has interrupt %0d.", idx))
  end
  if (m_intr_enable != null) begin
    `uvm_fatal("cfg_late", "m_intr_enable was set before defining interrupt.")
  end

  m_interrupts[idx] = '{name:           name,
                        enable_field:   null,
                        state_field:    null,
                        interrupt_type: interrupt_type};
endfunction

function interrupt_predictor_cfg::interrupt_desc_t
  interrupt_predictor_cfg::get_interrupt(int unsigned idx);

  if (!m_interrupts.exists(idx)) begin
    `uvm_fatal("unknown_intr",
               $sformatf("Cannot find an interrupt in m_interrupts with index %0d.", idx))
  end
  return m_interrupts[idx];
endfunction

function void interrupt_predictor_cfg::get_tracked(output interrupt_desc_t descs[$]);
  foreach (m_interrupts[i]) begin
    descs.push_back(m_interrupts[i]);
  end
endfunction

function uvm_reg interrupt_predictor_cfg::get_intr_enable();
  if (m_intr_enable == null) `uvm_fatal("reg", "The INTR_ENABLE register has not been set.")
  return m_intr_enable;
endfunction

function uvm_reg interrupt_predictor_cfg::get_intr_state();
  if (m_intr_state == null) `uvm_fatal("reg", "The INTR_STATE register has not been set.")
  return m_intr_state;
endfunction

function void interrupt_predictor_cfg::extract_interrupt(uvm_reg_field enable_field);
  uvm_reg_field state_field;
  int unsigned  intr_idx;
  string        intr_name = enable_field.get_name();

  state_field = m_intr_state.get_field_by_name(intr_name);
  if (state_field == null) begin
    `uvm_fatal("no_field",
               $sformatf("Cannot find a field in %0s called %0s.",
                         m_intr_state.get_full_name(), intr_name))
  end

  intr_idx = state_field.get_lsb_pos();

  // Do we have an entry in m_interrupts[intr_idx]? If so, this is an interrupt that the predictor
  // should reason about.
  if (m_interrupts.exists(intr_idx)) begin
    // Check that the entry doesn't already have enable_field / state_field. It shouldn't be
    // possible for that to have been created (because we'd need two fields with the same lsb in
    // INTR_STATE), but it's probably worth checking.
    if (m_interrupts[intr_idx].enable_field != null) begin
      `uvm_fatal("cfg", $sformatf("Interrupt at index %0d already had an enable_field.", intr_idx))
    end
    if (m_interrupts[intr_idx].state_field != null) begin
      `uvm_fatal("cfg", $sformatf("Interrupt at index %0d already had a state_field.", intr_idx))
    end

    m_interrupts[intr_idx].enable_field = enable_field;
    m_interrupts[intr_idx].state_field  = state_field;
  end
endfunction

function string interrupt_predictor_cfg::format_desc(interrupt_desc_t desc);
  return $sformatf("{name: %0s, interrupt_type: %0s}",
                   desc.name,
                   desc.interrupt_type.name());
endfunction
