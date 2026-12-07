// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

class rram_ctrl_sw_test extends rram_ctrl_base_test;
  `uvm_component_utils(rram_ctrl_sw_test)

  extern function new(string name="", uvm_component parent=null);
  extern function void build_phase(uvm_phase phase);

  // Configure the virtual sequence that dv_base_test::run_seq creates based on the requested
  //
  // An extension of dv_base_test::configure_sequence.
  extern function void configure_sequence(uvm_sequence seq);
endclass

function rram_ctrl_sw_test::new(string name="", uvm_component parent=null);
  super.new(name, parent);
endfunction

function void rram_ctrl_sw_test::build_phase(uvm_phase phase);
  super.build_phase(phase);
  test_seq_s = "rram_ctrl_main_vseq";
endfunction

function void rram_ctrl_sw_test::configure_sequence(uvm_sequence seq);
  rram_ctrl_main_vseq main_seq;

  super.configure_sequence(seq);

  if (!$cast(main_seq, seq)) begin
    `uvm_fatal("bad_seq", "Cannot cast seq to an rram_ctrl_main_vseq.")
  end

  // The main sequence covers the stimulus defined in the sw_op testpoint.
  //
  // Make the stream of SW operations longer (so that this test emphasises those operations).
  main_seq.m_num_sw_words = 1000;
  main_seq.m_num_host_ops = 100;

  // TODO:
  //    - Configure FIFO access patterns
  //    - Check the op_done interrupt
  //    - Check OP_STATUS.err and ERR_CODE.op_err
  //    - Check FIFO status and levels
endfunction
