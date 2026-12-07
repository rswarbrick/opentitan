// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

package rram_ctrl_test_pkg;
  // Dep packages
  import uvm_pkg::*;
  import cip_base_pkg::*;

  import rram_ctrl_env_pkg::rram_ctrl_env;
  import rram_ctrl_env_pkg::rram_ctrl_env_cfg;
  import rram_ctrl_env_pkg::rram_ctrl_main_vseq;

  `include "uvm_macros.svh"
  `include "dv_macros.svh"

  `include "rram_ctrl_base_test.sv"
  `include "rram_ctrl_smoke_test.sv"
  `include "rram_ctrl_sw_test.sv"
endpackage
