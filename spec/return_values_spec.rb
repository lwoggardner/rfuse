require 'spec_helper'

# Legacy (C) rfuse ignored the return value of callbacks documented as @return [void], success unless an Errno is raised
describe RFuse::Fuse do
  let(:dir_stat) { RFuse::Stat.directory(0o755) }
  let(:file_stat) { RFuse::Stat.file(0o644, size: 10) }
  let!(:mockfs) { m = mock('fuse'); m.stub(:getattr).and_return(nil); m }
  let(:mountpoint) { tempmount }

  context 'void callbacks returning a negative Integer' do
    before(:each) do
      mockfs.stub(:getattr).with(anything, '/').and_return(dir_stat)
      mockfs.stub(:getattr).with(anything, '/file').and_return(file_stat)
      mockfs.stub(:getattr).with(anything, '/dir').and_return(dir_stat)
    end

    it 'should succeed for truncate' do
      mockfs.should_receive(:truncate).with(anything, '/file', 5).and_return(-2048)
      with_fuse(mountpoint, mockfs) do
        File.truncate("#{mountpoint}/file", 5).should == 0
      end
    end

    it 'should succeed for unlink' do
      mockfs.should_receive(:unlink).with(anything, '/file').and_return(-2048)
      with_fuse(mountpoint, mockfs) do
        File.unlink("#{mountpoint}/file").should == 1
      end
    end

    it 'should succeed for mkdir' do
      mockfs.stub(:getattr).with(anything, '/newdir').and_return(nil, dir_stat)
      mockfs.should_receive(:mkdir).with(anything, '/newdir', anything).and_return(-1)
      with_fuse(mountpoint, mockfs) do
        Dir.mkdir("#{mountpoint}/newdir").should == 0
      end
    end

    it 'should succeed for rmdir' do
      mockfs.should_receive(:rmdir).with(anything, '/dir').and_return(-1)
      with_fuse(mountpoint, mockfs) do
        Dir.rmdir("#{mountpoint}/dir").should == 0
      end
    end

    it 'should succeed for rename' do
      mockfs.should_receive(:rename).with(anything, '/file', '/renamed').and_return(-1)
      with_fuse(mountpoint, mockfs) do
        File.rename("#{mountpoint}/file", "#{mountpoint}/renamed").should == 0
      end
    end

    it 'should succeed for chmod' do
      mockfs.should_receive(:chmod).with(anything, '/file', file_mode(0o600)).and_return(-1)
      with_fuse(mountpoint, mockfs) do
        File.chmod(0o600, "#{mountpoint}/file").should == 1
      end
    end
  end

  context 'void callbacks raising Errno' do
    it 'should still fail the operation' do
      mockfs.stub(:getattr).with(anything, '/file').and_return(file_stat)
      mockfs.should_receive(:unlink).with(anything, '/file').and_raise(Errno::EACCES)
      with_fuse(mountpoint, mockfs) do
        expect { File.unlink("#{mountpoint}/file") }.to raise_error(Errno::EACCES)
      end
    end
  end
end
