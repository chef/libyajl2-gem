# libyajl2

[![Gem Version](https://badge.fury.io/rb/libyajl2.svg)](https://badge.fury.io/rb/libyajl2)

This gem builds and installs a bundled copy of the [yajl](https://github.com/lloyd/yajl) 2.x JSON C library, for systems that don't provide one. It only ships the library and its headers. To parse or generate JSON from Ruby, use [ffi-yajl](https://github.com/chef/ffi-yajl), which depends on this gem.

## Installation

Building the library requires a C compiler and `make`.

```shell
gem install libyajl2
```

### Using the system yajl library

Set `USE_SYSTEM_LIBYAJL2` when installing to skip building the bundled library:

```shell
USE_SYSTEM_LIBYAJL2=1 gem install libyajl2
```

You then need to install yajl 2.x yourself, for example from your operating system's packages.

## Usage

The gem provides the paths to the bundled library and its headers:

```ruby
require "libyajl2"

Libyajl2.opt_path     # directory containing the compiled library
Libyajl2.include_path # directory containing the yajl/*.h headers
```

For example, to compile an extension against the bundled headers, add this to its `extconf.rb`:

```ruby
require "mkmf"
require "libyajl2"

$CFLAGS = "-I#{Libyajl2.include_path} #{$CFLAGS}"
```

## Troubleshooting

If the install fails with an "unhandled exception" from `extconf.rb`, the compiler or linker failed. The actual error is in `make.out`, in the same directory as `extconf.rb`:

```shell
cat "$(gem env gemdir)/gems/libyajl2-<version>/ext/libyajl2/make.out"
```

### `cannot find -lgmp`

Some Ruby builds link against libgmp, so its development package has to be installed. On Debian and Ubuntu:

```shell
apt-get install libgmp-dev
```

## Development

The yajl source is a git submodule, so clone the repository with `--recurse-submodules`. Then build the library and run the specs:

```shell
bundle install
bundle exec rake prep    # copy the yajl source and apply our patches
bundle exec rake compile # build the library
bundle exec rake headers # copy the headers into place
bundle exec rake spec
```

Use Linux for development. On macOS, `rake compile` currently fails when it installs the headers.

Changes to yajl itself go in `ext/libyajl2/patches` as patch files, which `rake prep` applies in filename order.

## License

This gem is licensed under the Apache License 2.0. See [LICENSE](./LICENSE). The bundled yajl library is covered by its own [license](https://github.com/lloyd/yajl/blob/master/COPYING).
