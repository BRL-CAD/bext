# Run with the installed tclsh to check package indexes and native extensions.
if {[catch {
    foreach name {Tcl Tk Itcl Thread Itk Tktable} {
        puts "$name [package require $name]"
    }
    wm withdraw .
    itcl::class BootstrapWidget {
        inherit itk::Widget
        constructor {args} {eval itk_initialize $args}
        method value {} {return 42}
    }
    BootstrapWidget .probe
    if {[.probe value] != 42} {error "Itcl/Itk method dispatch failed"}
    destroy .probe
    set worker [thread::create]
    if {[thread::send $worker {expr {6 * 7}}] != 42} {
        error "Thread dispatch failed"
    }
    thread::release $worker
    table .probe -rows 2 -cols 2
    destroy .probe
} message options]} {
    puts stderr [dict get $options -errorinfo]
    exit 1
}
puts "Tcl-family runtime passed"
exit 0
