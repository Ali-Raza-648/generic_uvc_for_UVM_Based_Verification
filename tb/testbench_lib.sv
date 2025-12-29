class testbench_lib extends uvm_test;

`uvm_component_utils(testbench_lib)

    testbench tb;

    // SEQUENCE HANDLE

    function new(string name, uvm_component parent = null);
        super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
        
        super.build_phase(phase);

        tb = testbench::type_id::create("tb",this);

    endfunction

    function void end_of_elaboration_phase(uvm_phase phase);
    
        uvm_top.print_topology();
    
    endfunction

    task run_phase(uvm_phase phase);

        phase.raise_objection(this);

        // SEQUENCE OBJECT

        // SEQUENCE_HANDLE.start(tb.agent.c_seqr);

        phase.drop_objection(this);

        phase.phase_done.set_drain_time(this, 2000ns);

    endtask

endclass