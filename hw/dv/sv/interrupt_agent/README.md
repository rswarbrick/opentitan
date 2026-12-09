# Interrupt agent

This simple passive-only agent tracks interrupt signals on an interface.
To use the agent, configure the agent config by calling its `define_interrupt` function for each interrupt.
Once this is done, the monitor will report interrupt events and changes of state.
