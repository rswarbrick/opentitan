// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Monitor that reports interrupt events on an interrupt_if
//
// As well as interrupts, this reports the edges of resets. This is convenient for an environment
// that's already subscribing to the interrupts and wants to see when the sender of the interrupts
// goes into reset. The reporting uses reset_edge_item and is "paired": a reset is only reported to
// end if it was previously reported to start.

class interrupt_monitor extends dv_base_monitor #(.ITEM_T (interrupt_base_seq_item),
                                                  .CFG_T (interrupt_agent_cfg));
  `uvm_component_utils(interrupt_monitor)

  // An analysis port that reports resets on the interrupt interface (used by interrupt_env to
  // detect resets)
  uvm_analysis_port #(reset_edge_item) m_reset_analysis_port;

  extern function new(string name, uvm_component parent);
  extern function void build_phase(uvm_phase phase);
  extern task run_phase(uvm_phase phase);

  // Collect interrupt items forever. This implements a task from dv_base_monitor.
  extern virtual protected task collect_trans();

  // Fill descs from cfg and check that it has at least one interrupt
  extern local function void get_descs(output interrupt_desc_t descs[$],
                                       input string            desc_use);

  // Set bits in cfg.m_vif._tracked_interrupts
  extern local function void set_tracked();

  // Collect interrupt items in the time between resets. This will run forever, but is killed if
  // reset is asserted.
  extern local task collect_between_resets();

  // Collect interrupt items for a particular interrupt. This will run forever, but is killed if
  // reset is asserted.
  extern local task collect_for_interrupt(int unsigned     idx,
                                          string           name,
                                          interrupt_type_e interrupt_type);
endclass

function interrupt_monitor::new(string name, uvm_component parent);
  super.new(name, parent);
endfunction

function void interrupt_monitor::build_phase(uvm_phase phase);
  super.build_phase(phase);
  m_reset_analysis_port = new("m_reset_analysis_port", this);
endfunction

task interrupt_monitor::run_phase(uvm_phase phase);
  set_tracked();
  super.run_phase(phase);
endtask

task interrupt_monitor::collect_trans();
  reset_edge_item start_reset_item, end_reset_item;
  bit             reset_reported;

  wait(!$isunknown(cfg.m_vif.rst_n));

  forever begin
    if (!cfg.m_vif.rst_n) begin
      cfg.in_reset = 1;

      start_reset_item = reset_edge_item::type_id::create("start_reset_item");
      start_reset_item.m_new_state = 0;
      m_reset_analysis_port.write(start_reset_item);
      reset_reported = 1;

      wait (cfg.m_vif.rst_n);
    end

    cfg.in_reset = 0;

    if (reset_reported) begin
      end_reset_item = reset_edge_item::type_id::create("end_reset_item");
      end_reset_item.m_new_state = 1;
      m_reset_analysis_port.write(end_reset_item);
    end
    reset_reported = 0;

    fork : isolation_fork begin
      fork
        wait (!cfg.m_vif.rst_n);
        begin
          collect_between_resets();
          `uvm_fatal("collect_stopped", "collect_between_resets finished.")
        end
      join_any
      disable fork;
    end join
  end
endtask

function void interrupt_monitor::get_descs(output interrupt_desc_t descs[$],
                                           input string            desc_use);
  cfg.get_descs(descs);
  if (descs.size() == 0) begin
    `uvm_fatal("no_interrupts",
               $sformatf("Cannot %0s because cfg.get_descs() returned '{}.", desc_use))
  end
endfunction

function void interrupt_monitor::set_tracked();
  bit [MaxInterrupts-1:0] mask;
  interrupt_desc_t        descs[$];

  get_descs(descs, "set tracked interrupts");

  foreach(descs[i]) mask |= (MaxInterrupts'(1) << descs[i].idx);

  cfg.m_vif._tracked_interrupts = mask;
endfunction

task interrupt_monitor::collect_between_resets();
  interrupt_desc_t descs[$];

  get_descs(descs, "collect interrupts");

  fork : isolation_fork begin
    foreach (descs[i]) begin
      int unsigned i_ = i;
      fork
        collect_for_interrupt(descs[i_].idx, descs[i_].name, descs[i_].interrupt_type);
      join_none
    end
    wait fork;
  end join
endtask

task interrupt_monitor::collect_for_interrupt(int unsigned     idx,
                                              string           name,
                                              interrupt_type_e interrupt_type);
  forever begin
    if (!cfg.m_vif.mon_cb.interrupts[idx]) begin
      // Wait for a posedge on the interrupt line (as sampled through the clocking block)
      @(cfg.m_vif.mon_cb iff cfg.m_vif.mon_cb.interrupts[idx]);

      case (interrupt_type)
        EventInterrupt: begin
          interrupt_event_seq_item item = interrupt_event_seq_item::type_id::create("item");
          item.m_idx = idx;
          analysis_port.write(item);
        end
        StatusInterrupt: begin
          interrupt_status_seq_item item = interrupt_status_seq_item::type_id::create("item");
          item.m_idx = idx;
          item.m_state = 1;
          analysis_port.write(item);
        end
      endcase
    end

    // Wait for the interrupt signal to drop again
    @(cfg.m_vif.mon_cb iff !cfg.m_vif.mon_cb.interrupts[idx]);

    // Nothing to report for an event interrupt. For a status interrupt, report that the state is
    // zero again.
    if (interrupt_type == StatusInterrupt) begin
      interrupt_status_seq_item item = interrupt_status_seq_item::type_id::create("item");
      item.m_idx = idx;
      item.m_state = 0;
      analysis_port.write(item);
    end
  end
endtask
