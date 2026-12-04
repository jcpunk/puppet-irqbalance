# @summary Manages irqbalance, which spreads hardware interrupts across CPUs.
#
# Puppet manages the entire environment file at $irqbalance_env_file, so local
# edits are overwritten on the next run. Set options through the parameters below.
#
# @example Minimal, accept all defaults
#   include irqbalance
#
# @example Pin specific IRQs and exclude CPUs from balancing
#   class { 'irqbalance':
#     ban_irq      => [24, 25],
#     ban_cpu_list => ['0', '56-63'],
#   }
#
# @example One-shot rebalancing at "boot" only
#   class { 'irqbalance':
#     oneshot => true,
#   }
#
# @param package_manage
#   Whether this module manages the irqbalance package. Set to false if package
#   installation is handled externally (for example a base image or another module).
#
# @param package_name
#   The package name as it appears in the distribution repository.
#
# @param package_ensure
#   The ensure value for the package resource. Use 'installed' to install without
#   upgrading, 'latest' to track updates, or a version string to pin.
#
# @param service_name
#   The systemd unit name for irqbalance.
#
# @param service_ensure
#   Desired state of the service: 'running' or 'stopped'. Forced to 'stopped' on
#   systems with fewer than two CPUs, because irqbalance cannot run there.
#
# @param service_enable
#   Whether the service starts at boot. Forced to false on systems with fewer than
#   two CPUs.
#
# @param irqbalance_binary
#   Absolute path to the irqbalance executable. Override for custom
#   prefixes, or odd locations.
#
# @param irqbalance_env_file
#   Absolute path to the environment file read by the systemd unit. Puppet writes
#   the whole file. The default comes from Hiera data per OS family: RedHat and
#   Fedora use /etc/sysconfig/irqbalance, Debian uses /etc/default/irqbalance.
#
# @param oneshot
#   When true, irqbalance rebalances once at startup and exits. Adds --oneshot and
#   a systemd drop-in with Type=oneshot and RemainAfterExit=yes.
#
# @param powerthresh
#   CPU count threshold below which irqbalance consolidates interrupts onto fewer
#   CPUs to save power. Equivalent to --powerthresh. Undef keeps the default.
#
# @param deepestcache
#   Deepest cache level (0 to 3) at which irqbalance groups IRQs. Equivalent to
#   --deepestcache. Undef keeps the irqbalance default of 2.
#
# @param policyscript
#   Absolute path to a script or directory irqbalance runs for each IRQ to choose a
#   policy. Equivalent to --policyscript. Any absolute path is accepted. The irqbalance
#   man page recommends /usr/libexec/irqbalance because SELinux may block other
#   locations, so choose a path your policy allows.
#
# @param migrateval
#   Minimum load improvement ratio before an IRQ migrates. 2 means 50% improvement,
#   4 means 25%. Equivalent to --migrateval. Undef migrates on any improvement.
#
# @param interval
#   Seconds between IRQ load samples. Equivalent to --interval. Undef keeps the
#   irqbalance default of 10.
#
# @param ban_irq
#   IRQ numbers irqbalance never assigns to any CPU. Equivalent to one --banirq per
#   entry.
#
# @param ban_mod
#   Kernel module names whose IRQs irqbalance never rebalances. Equivalent to one
#   --banmod per entry. Names may contain only [A-Za-z0-9_-], which blocks whitespace
#   and newlines that would corrupt the environment file. Hyphens are allowed because
#   some kernel module filenames use them.
#
# @param ban_cpu_list
#   CPU numbers and ranges to exclude from balancing, as strings or integers (for
#   example ['0', '6-11', '56-63']). Sets IRQBALANCE_BANNED_CPULIST. Empty keeps
#   the irqbalance default, which excludes isolated and adaptive-ticks CPUs.
#
# @param extra_args
#   Additional flags passed verbatim to irqbalance, one array element per argument.
#   The default '-j' (--journal) enables log output formatted for systemd-journal.
class irqbalance (
  Boolean                                               $package_manage      = true,
  String[1]                                             $package_name        = 'irqbalance',
  String[1]                                             $package_ensure      = 'installed',
  String[1]                                             $service_name        = 'irqbalance.service',
  Enum['running', 'stopped']                            $service_ensure      = 'running',
  Boolean                                               $service_enable      = true,
  Stdlib::Absolutepath                                  $irqbalance_binary   = '/usr/sbin/irqbalance',
  Stdlib::Absolutepath                                  $irqbalance_env_file = '/etc/sysconfig/irqbalance',
  Boolean                                               $oneshot             = false,
  Optional[Integer[0]]                                  $powerthresh         = undef,
  Optional[Integer[0, 3]]                               $deepestcache        = undef,
  Optional[Stdlib::Absolutepath]                        $policyscript        = undef,
  Optional[Integer[1]]                                  $migrateval          = undef,
  Optional[Integer[1]]                                  $interval            = undef,
  Array[Integer[0]]                                     $ban_irq             = [],
  Array[Pattern[/\A[A-Za-z0-9_-]+\z/]]                  $ban_mod             = [],
  Irqbalance::CpuList                                   $ban_cpu_list        = [],
  Array[String[1]]                                      $extra_args          = ['-j'],
) {
  if $package_manage {
    package { $package_name:
      ensure => $package_ensure,
      notify => Service[$service_name],
    }
  }

  $_cpu_ok = $facts.dig('processors', 'count') =~ Integer[2]
  if !$_cpu_ok and ($service_ensure == 'running' or $service_enable) {
    notice("irqbalance requires 2 or more CPUs; ${service_name} will be stopped and disabled")
  }

  service { $service_name:
    ensure => $_cpu_ok.bool2str($service_ensure, 'stopped'),
    enable => $_cpu_ok and $service_enable,
  }

  systemd::manage_dropin { 'puppet-oneshot.conf':
    ensure        => $oneshot.bool2str('present', 'absent'),
    unit          => $service_name,
    service_entry => {
      'Type'            => 'oneshot',
      'RemainAfterExit' => true,
    },
  }

  systemd::manage_dropin { 'puppet.conf':
    ensure        => 'present',
    unit          => $service_name,
    service_entry => {
      'EnvironmentFile' => $irqbalance_env_file,
      'ExecStart'       => ['', "${irqbalance_binary} --foreground \$IRQBALANCE_ARGS"],
    },
  }

  $_scalar_flags = {
    '--powerthresh'  => $powerthresh,
    '--deepestcache' => $deepestcache,
    '--policyscript' => $policyscript,
    '--migrateval'   => $migrateval,
    '--interval'     => $interval,
  }.filter |$k, $v| { $v =~ NotUndef }.map |$k, $v| { "${k}=${v}" }

  $_args = (
    [$oneshot.bool2str('--oneshot', '')]
    + $_scalar_flags
    + $ban_irq.map |$i| { "--banirq=${i}" }
    + $ban_mod.map |$m| { "--banmod=${m}" }
    + $extra_args
  ).filter |$a| { $a != '' }

  $_env_params = {
    'args'         => $_args,
    'ban_cpu_list' => $ban_cpu_list,
  }

  file { $irqbalance_env_file:
    ensure  => file,
    owner   => 'root',
    group   => 'root',
    mode    => '0644',
    content => epp('irqbalance/irqbalance.env.epp', $_env_params),
    notify  => Service[$service_name],
  }
}
