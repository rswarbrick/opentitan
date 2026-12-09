// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Monitor that reports interrupt events on an interrupt_if

class interrupt_monitor extends dv_base_monitor #(.ITEM_T (interrupt_base_seq_item),
                                                  .CFG_T (interrupt_agent_cfg));
  `uvm_component_utils(interrupt_monitor)

  extern function new(string name, uvm_component parent);

  // Collect interrupt items forever. This implements a task from dv_base_monitor.
  extern virtual protected task collect_trans();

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

task interrupt_monitor::collect_trans();
  wait(!$isunknown(cfg.m_vif.rst_n));
  cfg.in_reset = !cfg.m_vif.rst_n;
  forever begin
    wait (cfg.m_vif.rst_n);
    cfg.in_reset = 0;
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

    cfg.in_reset = 1;
  end
endtask

task interrupt_monitor::collect_between_resets();
  interrupt_desc_t descs[$];
  cfg.get_descs(descs);

  if (descs.size() == 0) begin
    `uvm_fatal("no_interrupts", "Cannot collect interrupts because cfg.get_descs() returned '{}.")
  end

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
          item.m_name = name;
          analysis_port.write(item);
        end
        StatusInterrupt: begin
          interrupt_status_seq_item item = interrupt_status_seq_item::type_id::create("item");
          item.m_idx = idx;
          item.m_name = name;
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
      item.m_name = name;
      item.m_state = 0;
      analysis_port.write(item);
    end
  end    
endtask
