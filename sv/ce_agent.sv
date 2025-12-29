class ce_agent extends uvm_agent;

    ce_sequencer c_seqr;
    ce_driver c_driv;
    ce_monitor c_mon;

    `uvm_component_utils_begin(ce_agent)
        `uvm_field_enum(uvm_active_passive_enum, is_active, UVM_ALL_ON)
    `uvm_component_utils_end

    // uvm_active_passive_enum is_active = UVM_ACTIVE;

    function new(string name, uvm_component parent);
        super.new(name,parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);

        c_mon = ce_monitor::type_id::create("c_mon",this);

        if (is_active == UVM_ACTIVE) begin
            
            c_seqr = ce_sequencer::type_id::create("c_seqr",this);
            c_driv = ce_driver::type_id::create("c_driv",this);
        end

    endfunction

    function void connect_phase(uvm_phase phase);

        if (is_active == UVM_ACTIVE) begin
            c_driv.seq_item_port.connect(c_seqr.seq_item_export);
        end     
    endfunction

    //COMPLETED DO NOT ADD BELOW OR ABOVE

endclass