use strict;
use warnings;
use lib 't';
use Server;
use PXDE::XCB;
my $server = Server->start;
my $count = $ENV{PXDE_XCB_STRESS_CYCLES} || 1000;
my @before = glob '/proc/self/fd/*';
for (1 .. $count) {
    my $x = PXDE::XCB->new(display => $server->display);
    die 'screen missing' unless $x->screen->{root};
    if ($_ % 2) { $x->close; $x->close }
    eval { die "intentional exception\n" };
    eval { PXDE::XCB->new(display => "bad\0display") };
}
my @after = glob '/proc/self/fd/*';
die 'file descriptor leak' unless @before == @after;
print "Completed $count connection cycles; descriptor count unchanged.\n";
