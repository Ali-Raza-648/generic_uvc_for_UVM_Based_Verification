class ce_seqs extends uvm_sequence #(ce_packet);

`uvm_object_utils(ce_seqs)

    function new(string name = "ce_seqs");
        super.new(name);
    endfunction

    task body();
        
        //HARD CODED VALUES CAN BE ASSIGN WHERE REQUIRED (DEPEND ON DUT)

        ce_packet pkt;
        pkt = ce_packet::type_id::create("pkt_1"); // WILL CREATE WHEN START NEW SEQUENCE 

        repeat(5) begin
        
            `uvm_do(pkt) // Randomize & send
            // Or using base methods:
            // start_item(pkt);
            // pkt.randomize();
            // finish_item(pkt);
            
        end

    endtask

endclass