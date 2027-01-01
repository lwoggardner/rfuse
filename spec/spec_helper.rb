require 'rfuse'
require 'tmpdir'

class FileModeMatcher
    def initialize(expected)
        @expected = expected
    end

    def description
        "file mode #{@expected}"
    end

    def ==(actual)
        (actual | RFuse::Stat::S_IFMT) ==  (@expected | RFuse::Stat::S_IFMT)
    end
end

module DoubleAliases
  def mock(*args, &block)
    double(*args, &block)
  end
  alias stub mock
end


module RFuseHelper
    # Runs the single threaded fuse loop
    # on a pre configured mock fuse filesystem
    # Executes fork block in a separate process
    # that is expected to return success
    def with_fuse(mnt,mockfs,*options,&fork_block)

        fuse = RFuse::FuseDelegator.new(mockfs,mnt, *options)
        fuse.mounted?.should be(true)
        fork_fuse(fuse) do
            begin
              sleep 1
              fork_block.call() if fork_block
            ensure
              fusermount(mnt)
            end
        end
        fuse.open_files.should be_empty()
        fuse.mounted?.should be_falsey()
    end

    def fork_fuse(fuse,&fork_block)

      fpid = Kernel.fork() { fork_block.call() }

      fuse.loop

      pid,result = Process.waitpid2(fpid)
      result.should be_success
    end

    # From a forked child, wait until the fuse loop has answered a request.
    # The loop's signal traps are installed before it processes requests, so it is then safe to signal it.
    #
    # File.stat blocks until the loop answers (or the filesystem is unmounted), so it runs in a thread with a timeout.
    # On timeout we return anyway: the caller's signal may then get the default action and fail the test,
    # but not signalling at all would leave the parent's loop running forever.
    def wait_for_fuse(mnt, timeout: 10)
        waiter = Thread.new do
            File.stat(mnt)
        rescue SystemCallError
            # any response will do
        end
        return true if waiter.join(timeout)

        warn "wait_for_fuse: no response from #{mnt} within #{timeout}s"
        false
    end

    def fusermount(mnt)
      until system("fusermount -u #{mnt}") #">/dev/null 2>&1")
        puts "unmount failed #{mnt}"
        sleep(0.5)
      end
    end

    def file_mode(mode)
        FileModeMatcher.new(mode)
    end

    def tempmount()
        Dir.mktmpdir("rfuse-spec")
    end

    # Generate a set of times with non-zero usec values
    def usec_times(*increments)
        increments.collect { |inc|
            begin
                time = Time.now() + inc
                sleep(0.001)
            end until time.usec != 0
            time
        }
    end

end

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = [:should, :expect]
  end
  config.mock_with :rspec do |c|
    c.syntax = [:should, :expect]
  end

  config.after(:suite) do
      Dir.glob(Dir.tmpdir + "/rfuse-spec*") do |dir|
          count = 0
          begin
            system("fusermount -u #{dir} >/dev/null 2>&1")
            FileUtils.rmdir(dir)
          rescue Errno::EBUSY
            #puts "Cleaning up #{dir} is busy, retrying..."
            sleep(0.5)
            count = count + 1
            retry unless count > 3
          end
      end
  end

  config.include RFuseHelper
  config.include DoubleAliases
end
