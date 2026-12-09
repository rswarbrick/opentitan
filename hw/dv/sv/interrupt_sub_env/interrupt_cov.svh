// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class interrupt_cov extends uvm_component;
  `uvm_component_utils(interrupt_cov)

  // A map from interrupt index to name.
  local string m_idx_to_name[int unsigned];

  // Maps from names of event/status interrupts to their associated cgs.
  local interrupt_cg_wrap m_cgs[string];

  // A flag that gets set after build_phase has run (to spot attempted late configuration)
  local bit m_built;

  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);

  // Define a named interrupt, with type (Event or Status)
  //
  // Call this before build_phase
  extern function void define_interrupt(int unsigned     idx,
                                        string           name,
                                        interrupt_type_e interrupt_type);

  // The given interrupt has just been triggered or changed state.
  //
  // If the interrupt at index idx is an Event interrupt, this means that the interrupt has been
  // triggered. The intr_state argument is ignored, and intr_en shows whether the interrupt line is
  // enabled.
  //
  // If the interrupt is a Status interrupt, this means that the interrupt has changed state. The
  // intr_state argument gives the new state and intr_en shows whether the interrupt line is
  // enabled.
  //
  // This is called by the predictor when intr_en=0, but called by the scoreboard when intr_en=1 (in
  // order to make sure we only call it when we see the resulting interrupt).
  extern function void sample_interrupt(int unsigned idx, bit intr_state, bit intr_en);

  // The INTR_TEST field for the given interrupt has just been written with intr_test. This is
  // called for both Event and Status interrupts. For Status interrupts, it matters what INTR_STATE
  // contained, which is passed with the intr_state argument.
  //
  // This is called by register callbacks when they see a write to INTR_TEST
  extern function void sample_intr_test_write(string interrupt_name,
                                              bit    intr_test,
                                              bit    intr_state);
endclass

function interrupt_cov::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction

function void interrupt_cov::build_phase(uvm_phase phase);
  super.build_phase(phase);
  m_built = 1;
endfunction

function void interrupt_cov::define_interrupt(int unsigned     idx,
                                              string           name,
                                              interrupt_type_e interrupt_type);
  if (m_built) `uvm_fatal("cfg", "Cannot define interrupt: build_phase has already run.")

  if (m_idx_to_name.exists(idx)) begin
    `uvm_fatal("cfg", $sformatf("There is already an interrupt defined at index %0d.", idx))
  end
  if (m_cgs.exists(name)) begin
    `uvm_fatal("cfg", $sformatf("Interrupt '%0s' already has associated covergroups.", name))
  end

  m_idx_to_name[idx] = name;

  case (interrupt_type)
    EventInterrupt: begin
      event_interrupt_cg_wrap wrapper = new(name);
      m_cgs[name] = wrapper;
    end
    StatusInterrupt: begin
      status_interrupt_cg_wrap wrapper = new(name);
      m_cgs[name] = wrapper;
    end
  endcase
endfunction

function void interrupt_cov::sample_interrupt(int unsigned idx, bit intr_state, bit intr_en);
  string name;

  if (!m_idx_to_name.exists(idx)) begin
    `uvm_fatal("no_name", $sformatf("No interrupt name for index %0d.", idx))
  end

  name = m_idx_to_name[idx];

  if (!m_cgs.exists(name)) begin
    `uvm_fatal("no_cg", $sformatf("No cgs registered for interrupt '%0s'.", name))
  end

  m_cgs[name].sample_interrupt(intr_state, intr_en);
endfunction

function void interrupt_cov::sample_intr_test_write(string interrupt_name,
                                                    bit    intr_test,
                                                    bit    intr_state);

  if (!m_cgs.exists(interrupt_name)) begin
    `uvm_fatal("no_cg", $sformatf("No cgs registered for interrupt '%0s'.", interrupt_name))
  end
  m_cgs[interrupt_name].sample_intr_test(intr_test, intr_state);
endfunction
