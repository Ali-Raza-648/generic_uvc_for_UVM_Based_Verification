class ce_monitor extends uvm_monitor;

`uvm_component_utils(ce_monitor)

    virtual ce_if vif;

    uvm_analysis_port #(ce_packet) ce_mon_p;

    function new(string name, uvm_component parent);
        super.new(name,parent);
        ce_mon_p = new("ce_mon_p",this);
    endfunction

    function void build_phase (uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual ce_if)::get(this,"", "ce_vif", vif))
            `uvm_fatal("NOVIF", "ce_if interface not set as observed in ce_monitor!")
    endfunction

    task run_phase(uvm_phase phase);

        ce_packet pkt;

        forever begin 

            //MADE OBJECT OF PKT AND PACKED SIGNALS IN PKT WHENEVER DUT AVAILABLE

            `uvm_info(get_type_name(), $sformatf("Packet Collected in ce_monitor:\n%s", pkt.sprint()), UVM_HIGH)
            //ce_mon_p.write(pkt);

        end
        
    endtask

endclass
