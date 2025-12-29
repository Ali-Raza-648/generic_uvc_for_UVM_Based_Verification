class testbench extends uvm_env;

`uvm_component_utils(testbench)

    ce_agent agent;

    function new(string name, uvm_component parent);
        super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
        
        super.build_phase(phase);

        agent = ce_agent::type_id::create("agent",this);

        //SCOREBOARD INITIALIZATION DONE HERE IF NEEDED

    endfunction

    function void connect_phase(uvm_phase phase);

        //TLM PORTS CONNECTIONS SHOULD BE MADE HERE
        
    endfunction

endclass