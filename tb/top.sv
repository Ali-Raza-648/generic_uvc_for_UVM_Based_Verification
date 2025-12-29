module top();

    import uvm_pkg::*;
    
    `include "uvm_macros.svh"

    import ce_pkg::*;

    `include "testbench.sv"

    `include "testbench_lib.sv"

    ce_if ce_if_inst();

    // DUT instantiation

    initial begin

        uvm_config_db#(virtual ce_if)::set(null, "*.tb.agent.*", "ce_vif", ce_if_inst);

        run_test();
    
    end
    
endmodule