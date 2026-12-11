# Interrupt agent

This simple passive-only agent tracks interrupt signals on an interface.
To use the agent, configure the agent config by calling its `define_interrupt` function for each interrupt.
Once this is done, the monitor will report interrupt events and changes of state.

Note that this only reports *changes* of state.
If the monitor starts running when a status interrupt is already high, it won't send an item to report it.
It will send an item with `m_state = 0` if that interrupt later drops.
Similarly, there will be no status item that reports a high status interrupt being cleared at reset.
In particular, integrating the changes to calculate the current state will not work.

To get the current value of a status interrupt line, look directly at the interface.
In OpenTitan, this will be driven from registers with `INTR_STATE & INTR_ENABLE`.
