require 'spec_helper'

describe 'irqbalance' do
  let(:redhat_facts) do
    {
      'os' => { 'family' => 'RedHat', 'name' => 'AlmaLinux', 'release' => { 'major' => '10' } },
      'path' => '/bin:/usr/bin',
      'processors' => { 'count' => 2 },
    }
  end

  let(:debian_facts) do
    redhat_facts.merge({
                         'os' => { 'family' => 'Debian', 'name' => 'Debian', 'release' => { 'major' => '13' } },
                       })
  end

  let(:ubuntu_facts) do
    redhat_facts.merge({
                         'os' => { 'family' => 'Debian', 'name' => 'Ubuntu', 'release' => { 'major' => '24' } },
                       })
  end

  let(:single_cpu_facts) { redhat_facts.merge({ 'processors' => { 'count' => 1 } }) }

  on_supported_os.each do |os, os_facts|
    context "on #{os}" do
      let(:facts) { os_facts.merge({ 'processors' => { 'count' => 2 } }) }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_class('irqbalance') }
    end
  end

  context 'with default parameters on RedHat' do
    let(:facts) { redhat_facts }

    it { is_expected.to compile.with_all_deps }

    it {
      is_expected.to contain_package('irqbalance')
        .with_ensure('installed')
        .that_notifies('Service[irqbalance.service]')
    }

    it {
      is_expected.to contain_service('irqbalance.service')
        .with_ensure('running')
        .with_enable(true)
    }

    it {
      is_expected.to contain_systemd__manage_dropin('puppet-oneshot.conf')
        .with_ensure('absent')
        .with_unit('irqbalance.service')
    }

    it {
      is_expected.to contain_systemd__manage_dropin('puppet.conf')
        .with_ensure('present')
        .with_unit('irqbalance.service')
        .with_service_entry({
                              'EnvironmentFile' => '/etc/sysconfig/irqbalance',
                              'ExecStart' => [
                                '',
                                '/usr/sbin/irqbalance --foreground $IRQBALANCE_ARGS',
                              ],
                            })
    }

    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance')
        .with_ensure('file')
        .with_owner('root')
        .with_group('root')
        .with_mode('0644')
        .that_notifies('Service[irqbalance.service]')
    }

    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(<<~ENV)
        # This file is controlled by Puppet. Local edits will be overwritten.

        # irqbalance is a daemon process that distributes interrupts across CPUs.
        # This is the environment file that is specified to systemd via the
        # EnvironmentFile key in the service unit file.

        # cpulist of CPUs to exclude from rebalancing (e.g. '0,6-11,56-63').
        # If unset, irqbalance excludes isolated and adaptive-ticks CPUs by default.
        #IRQBALANCE_BANNED_CPULIST=""

        # Arguments passed directly to the irqbalance daemon.
        IRQBALANCE_ARGS="-j"
      ENV
    }
  end

  context 'on Debian' do
    let(:facts) { debian_facts }

    it {
      is_expected.to contain_file('/etc/default/irqbalance')
        .with_ensure('file')
        .with_content(%r{^IRQBALANCE_ARGS="-j"$})
    }
    it { is_expected.not_to contain_file('/etc/sysconfig/irqbalance') }
  end

  context 'on Ubuntu (os.family Debian)' do
    let(:facts) { ubuntu_facts }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_file('/etc/default/irqbalance').with_ensure('file') }
  end

  context 'with package_manage false' do
    let(:facts) { redhat_facts }
    let(:params) { { 'package_manage' => false } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_package('irqbalance') }
    it { is_expected.to contain_service('irqbalance.service').with_ensure('running') }
  end

  context 'with a package_ensure version pin' do
    let(:facts) { redhat_facts }
    let(:params) { { 'package_ensure' => '1.9.4-6.el10' } }

    it { is_expected.to contain_package('irqbalance').with_ensure('1.9.4-6.el10') }
  end

  context 'with package_name and service_name overrides' do
    let(:facts) { redhat_facts }
    let(:params) do
      {
        'package_name' => 'irqbalance-custom',
        'service_name' => 'irqbalance-custom.service',
      }
    end

    it { is_expected.to contain_package('irqbalance-custom').that_notifies('Service[irqbalance-custom.service]') }
    it { is_expected.to contain_service('irqbalance-custom.service').with_ensure('running') }
    it {
      is_expected.to contain_systemd__manage_dropin('puppet.conf')
        .with_unit('irqbalance-custom.service')
    }
    it {
      is_expected.to contain_systemd__manage_dropin('puppet-oneshot.conf')
        .with_unit('irqbalance-custom.service')
    }
  end

  context 'with service_ensure stopped and service_enable true' do
    let(:facts) { redhat_facts }
    let(:params) { { 'service_ensure' => 'stopped', 'service_enable' => true } }

    it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(true) }
  end

  context 'with service_ensure running and service_enable false' do
    let(:facts) { redhat_facts }
    let(:params) { { 'service_ensure' => 'running', 'service_enable' => false } }

    it { is_expected.to contain_service('irqbalance.service').with_ensure('running').with_enable(false) }
  end

  context 'with service_ensure stopped and service_enable false' do
    let(:facts) { redhat_facts }
    let(:params) { { 'service_ensure' => 'stopped', 'service_enable' => false } }

    it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
  end

  context 'with oneshot true' do
    let(:facts) { redhat_facts }
    let(:params) { { 'oneshot' => true } }

    it {
      is_expected.to contain_systemd__manage_dropin('puppet-oneshot.conf')
        .with_ensure('present')
        .with_unit('irqbalance.service')
        .with_service_entry({
                              'Type' => 'oneshot',
                              'RemainAfterExit' => true,
                            })
    }
    it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{^IRQBALANCE_ARGS="--oneshot -j"$}) }
  end

  context 'with a custom irqbalance_binary' do
    let(:facts) { redhat_facts }
    let(:params) { { 'irqbalance_binary' => '/opt/spack/bin/irqbalance' } }

    it {
      is_expected.to contain_systemd__manage_dropin('puppet.conf')
        .with_service_entry({
                              'EnvironmentFile' => '/etc/sysconfig/irqbalance',
                              'ExecStart' => [
                                '',
                                '/opt/spack/bin/irqbalance --foreground $IRQBALANCE_ARGS',
                              ],
                            })
    }
  end

  context 'with a custom irqbalance_env_file' do
    let(:facts) { redhat_facts }
    let(:params) { { 'irqbalance_env_file' => '/opt/irq/env' } }

    it { is_expected.to contain_file('/opt/irq/env').with_ensure('file').with_content(%r{IRQBALANCE_ARGS}) }
    it { is_expected.not_to contain_file('/etc/sysconfig/irqbalance') }
    it {
      is_expected.to contain_systemd__manage_dropin('puppet.conf')
        .with_service_entry({
                              'EnvironmentFile' => '/opt/irq/env',
                              'ExecStart' => [
                                '',
                                '/usr/sbin/irqbalance --foreground $IRQBALANCE_ARGS',
                              ],
                            })
    }
  end

  context 'with each scalar flag set alone' do
    let(:facts) { redhat_facts }

    {
      'powerthresh' => [{ 'powerthresh' => 0 }, '--powerthresh=0'],
      'deepestcache' => [{ 'deepestcache' => 3 }, '--deepestcache=3'],
      'policyscript' => [{ 'policyscript' => '/usr/libexec/irqbalance/p.sh' }, '--policyscript=/usr/libexec/irqbalance/p.sh'],
      'migrateval' => [{ 'migrateval' => 4 }, '--migrateval=4'],
      'interval' => [{ 'interval' => 5 }, '--interval=5'],
    }.each do |name, (params_hash, flag)|
      context "with #{name}" do
        let(:params) { params_hash }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{IRQBALANCE_ARGS="-j #{Regexp.escape(flag)}"|IRQBALANCE_ARGS="#{Regexp.escape(flag)} -j"}) }
      end
    end
  end

  context 'with boundary values for scalar flags' do
    let(:facts) { redhat_facts }

    context 'deepestcache 0 and 3' do
      [0, 3].each do |v|
        context "value #{v}" do
          let(:params) { { 'deepestcache' => v } }

          it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{--deepestcache=#{v}}) }
        end
      end
    end

    context 'migrateval 1' do
      let(:params) { { 'migrateval' => 1 } }

      it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{--migrateval=1}) }
    end

    context 'interval 1' do
      let(:params) { { 'interval' => 1 } }

      it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{--interval=1}) }
    end
  end

  context 'with ban_irq values' do
    let(:facts) { redhat_facts }
    let(:params) { { 'ban_irq' => [0, 24, 25] } }

    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance')
        .with_content(%r{IRQBALANCE_ARGS="-j --banirq=0 --banirq=24 --banirq=25"|IRQBALANCE_ARGS="--banirq=0 --banirq=24 --banirq=25 -j"})
    }
  end

  context 'with ban_mod values' do
    let(:facts) { redhat_facts }
    let(:params) { { 'ban_mod' => ['nvme', 'foo-bar'] } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{--banmod=nvme}) }
    it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{--banmod=foo-bar}) }
  end

  context 'with ban_cpu_list values' do
    let(:facts) { redhat_facts }
    let(:params) { { 'ban_cpu_list' => ['0', '6-11', 56] } }

    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance')
        .with_content(%r{^IRQBALANCE_BANNED_CPULIST="0,6-11,56"$})
        .without_content(%r{^#IRQBALANCE_BANNED_CPULIST})
    }
  end

  context 'with an empty ban_cpu_list' do
    let(:facts) { redhat_facts }

    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance')
        .with_content(%r{^#IRQBALANCE_BANNED_CPULIST=""$})
        .without_content(%r{^IRQBALANCE_BANNED_CPULIST=})
    }
  end

  context 'with extra_args overriding the default' do
    let(:facts) { redhat_facts }
    let(:params) { { 'extra_args' => ['--beep', '--boop'] } }

    it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{IRQBALANCE_ARGS="--beep --boop"$}) }
  end

  context 'with empty extra_args' do
    let(:facts) { redhat_facts }
    let(:params) { { 'extra_args' => [] } }

    it { is_expected.to contain_file('/etc/sysconfig/irqbalance').with_content(%r{IRQBALANCE_ARGS=""$}) }
  end

  context 'with every tuning parameter set' do
    let(:facts) { redhat_facts }
    let(:params) do
      {
        'oneshot' => true,
        'powerthresh' => 389,
        'ban_irq' => [3, 7],
        'ban_mod' => ['a', 'b_c'],
        'ban_cpu_list' => ['0', '0-11', 4],
        'deepestcache' => 3,
        'policyscript' => '/usr/bin/foo.sh',
        'migrateval' => 4,
        'interval' => 5,
        'extra_args' => ['--beep', '--boop'],
      }
    end

    it { is_expected.to compile.with_all_deps }
    it {
      is_expected.to contain_file('/etc/sysconfig/irqbalance')
        .with_content(%r{^IRQBALANCE_BANNED_CPULIST="0,0-11,4"$})
        .with_content(%r{^IRQBALANCE_ARGS="--oneshot --powerthresh=389 --deepestcache=3 --policyscript=/usr/bin/foo.sh --migrateval=4 --interval=5 --banirq=3 --banirq=7 --banmod=a --banmod=b_c --beep --boop"$})
    }
  end

  context 'single CPU host' do
    let(:facts) { single_cpu_facts }

    it { is_expected.to compile.with_all_deps }
    it {
      is_expected.to contain_service('irqbalance.service')
        .with_ensure('stopped')
        .with_enable(false)
    }

    context 'with service_ensure stopped and service_enable false' do
      let(:params) { { 'service_ensure' => 'stopped', 'service_enable' => false } }

      it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
      it { is_expected.to compile.with_all_deps }
    end

    context 'with service_ensure stopped and service_enable true' do
      let(:params) { { 'service_ensure' => 'stopped', 'service_enable' => true } }

      it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
    end

    context 'with service_ensure running and service_enable false' do
      let(:params) { { 'service_ensure' => 'running', 'service_enable' => false } }

      it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
    end
  end

  context 'with zero processors reported' do
    let(:facts) { redhat_facts.merge({ 'processors' => { 'count' => 0 } }) }

    it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
  end

  context 'with processors fact missing' do
    let(:facts) { redhat_facts.reject { |k, _| k == 'processors' } }

    it { is_expected.to contain_service('irqbalance.service').with_ensure('stopped').with_enable(false) }
  end

  context 'validation: invalid types are rejected' do
    let(:facts) { redhat_facts }

    {
      'ban_cpu_list with negative int' => { 'ban_cpu_list' => [-1] },
      'ban_cpu_list with negative string' => { 'ban_cpu_list' => ['-1'] },
      'ban_cpu_list with newline injection' => { 'ban_cpu_list' => ["0\nIRQBALANCE_ARGS=x"] },
      'ban_cpu_list with bad range' => { 'ban_cpu_list' => ['1-2-3'] },
      'ban_irq with negative value' => { 'ban_irq' => [-1] },
      'ban_mod with space' => { 'ban_mod' => ['foo bar'] },
      'ban_mod with newline injection' => { 'ban_mod' => ["foo\nIRQBALANCE_ARGS=x"] },
      'ban_mod with empty string' => { 'ban_mod' => [''] },
      'powerthresh negative' => { 'powerthresh' => -1 },
      'deepestcache above 3' => { 'deepestcache' => 4 },
      'deepestcache negative' => { 'deepestcache' => -1 },
      'migrateval zero' => { 'migrateval' => 0 },
      'interval zero' => { 'interval' => 0 },
      'policyscript relative' => { 'policyscript' => 'relative/path.sh' },
      'irqbalance_binary relative' => { 'irqbalance_binary' => 'irqbalance' },
      'irqbalance_env_file relative' => { 'irqbalance_env_file' => 'irqbalance.env' },
      'service_ensure invalid' => { 'service_ensure' => 'restarted' },
      'oneshot not boolean' => { 'oneshot' => 'yes' },
      'package_manage not boolean' => { 'package_manage' => 'no' },
      'extra_args with empty entry' => { 'extra_args' => [''] },
      'package_name empty' => { 'package_name' => '' },
      'service_name empty' => { 'service_name' => '' },
    }.each do |name, params_hash|
      context name do
        let(:params) { params_hash }

        it { is_expected.not_to compile }
      end
    end
  end

  context 'validation: accepted edge values' do
    let(:facts) { redhat_facts }

    {
      'ban_cpu_list single CPU' => { 'ban_cpu_list' => ['0'] },
      'ban_cpu_list integer 0' => { 'ban_cpu_list' => [0] },
      'ban_cpu_list range' => { 'ban_cpu_list' => ['56-63'] },
      'ban_irq 0' => { 'ban_irq' => [0] },
      'powerthresh 0' => { 'powerthresh' => 0 },
    }.each do |name, params_hash|
      context name do
        let(:params) { params_hash }

        it { is_expected.to compile.with_all_deps }
      end
    end
  end
end
