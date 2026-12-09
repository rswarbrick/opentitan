// Copyright lowRISC contributors (OpenTitan project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0
//
// Interface to track interrupts

interface interrupt_if
  import interrupt_agent_pkg::MaxInterrupts;
(
  input wire                     clk,
  input wire                     rst_n,
  input wire [MaxInterrupts-1:0] interrupts
);

  default clocking @(posedge clk); endclocking
  default disable iff (!rst_n);

  clocking mon_cb @(posedge clk);
    input interrupts;
  endclocking

endinterface
