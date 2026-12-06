package PXDE::XCB;
use 5.020;
use strict;
use warnings;
our $VERSION = '0.001';
require XSLoader;
XSLoader::load(__PACKAGE__, $VERSION);
sub new {
    my ($class, %args) = @_;
    die "Unknown connection option: $_\n" for grep { $_ ne 'display' } keys %args;
    return $class->_connect($args{display});
}
sub CLONE_SKIP { 1 }
1;

__END__

=head1 NAME

PXDE::XCB - Small native XCB binding for Linux

=head1 SYNOPSIS

 use PXDE::XCB;
 my $x = PXDE::XCB->new(display => ':0');
 my $screen = $x->screen;
 print "$screen->{width_in_pixels} x $screen->{height_in_pixels}\n";
 $x->close;

=head1 CONNECTIONS

=head2 new(display => $name)

Connect to an X11 server. Omit display, or pass undef, to use DISPLAY.
An invalid display or failed connection throws an exception. Connection
setup may block. The selected screen comes from the display name.

=head2 close

Release the connection with xcb_disconnect. Calling close again is harmless.
Other operations on a closed connection throw an exception. Destruction also
releases an open connection, including when Perl unwinds after an exception.

=head2 has_error

Return XCB's connection error code, or zero if no failure has been detected.
This does not actively probe the server. A failure may be detected by later I/O.

=head2 file_descriptor

Return the borrowed connection descriptor for readiness monitoring. Do not
close it, change its flags, or read or write it directly. Only XCB may do I/O.

=head2 screen

Return a new hash reference containing C<number>, C<root>, C<width_in_pixels>,
C<height_in_pixels>, C<width_in_millimeters>, C<height_in_millimeters>,
C<root_depth>, C<root_visual>, C<black_pixel> and C<white_pixel>.
This is a copy of setup data. It is not updated when a display is resized.

=head2 flush

Send buffered requests. Returns a positive value on success and zero or a
negative value on failure. This may block under backpressure.

=head1 OWNERSHIP

Native pointers are never returned to Perl. Connections are held in private
XS magic; copied Perl references share one connection. Changing an object's
blessing does not remove its native cleanup.

Every operation, including close, rejects connections inherited through fork.
Open a new connection in the child. When an inherited object is destroyed in
the child, only its copied descriptor is closed. Inherited libxcb heap memory
is left for process exit, because entering inherited mutexes is unsafe. Close
before fork when the child will be long-lived and does not need this copy.

Connections cannot be cloned into ithreads (CLONE_SKIP). Each thread must
open its own. Internal magic also clears native state during interpreter
cloning as a second safeguard. Never share a connection between interpreters.

=head1 REQUIREMENTS

Linux, Perl 5.20 or later, a Perl XS build toolchain, and libxcb.so.1 with the
required public symbols. Bundled headers come from upstream 1.17.0. That is
not a claim that runtime 1.17.0 is required. See vendor/README.md for provenance
and TESTING.md for tested runtimes. No XCB development package is needed.

=head1 LICENSE

Copyright (c) 2026 Joshua S. Day. This binding uses the MIT license.
Bundled XCB headers retain their upstream licenses in the vendor directory.

=cut
