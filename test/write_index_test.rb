# frozen_string_literal: true

require_relative "test_helper"

class WriteIndexTest < Minitest::Test
  def test_bam_saves_default_index_on_close
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.bam")
      header = bam_header
      HTS::Bam.open(path, "wb", threads: 2, build_index: true) do |bam|
        bam.write_header(header)
        bam << bam_record(header, 100)
        bam << bam_record(header, 300)
        refute File.exist?("#{path}.bai")
      end

      assert File.exist?("#{path}.bai")
      assert_equal [300], indexed_positions(HTS::Bam, path, "chr1:250-350")
    end
  end

  def test_bcf_saves_custom_index_on_close
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.bcf")
      index = File.join(dir, "custom.csi")
      header = bcf_header
      HTS::Bcf.open(path, "wb", index:, threads: 2, build_index: true) do |bcf|
        bcf.write_header(header)
        bcf << bcf_record(header, 100)
        bcf << bcf_record(header, 300)
        refute File.exist?(index)
      end

      refute File.exist?("#{path}.csi")
      assert File.exist?(index)
      assert_equal [300], indexed_positions(HTS::Bcf, path, "chr1:250-350", index:)
    end
  end

  def test_bcf_saves_index_for_header_without_records
    Dir.mktmpdir do |dir|
      path = File.join(dir, "empty.bcf")
      HTS::Bcf.open(path, "wb", build_index: true) { |bcf| bcf.write_header(bcf_header) }

      assert File.exist?("#{path}.csi")
      assert_empty indexed_positions(HTS::Bcf, path, "chr1:1-100")
    end
  end

  def test_bgzf_vcf_indexes_contigs_in_file_order
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.vcf.gz")
      header = bcf_header
      HTS::Bcf.open(path, "wz", threads: 2, build_index: true) do |vcf|
        vcf.write_header(header)
        vcf << bcf_record(header, 100, rid: 1)
        vcf << bcf_record(header, 300)
      end

      assert File.exist?("#{path}.csi")
      assert_equal [100], indexed_positions(HTS::Bcf, path, "chr2:1-200")
      assert_equal [300], indexed_positions(HTS::Bcf, path, "chr1:250-350")
    end
  end

  def test_unsorted_bam_does_not_save_index
    Dir.mktmpdir do |dir|
      path = File.join(dir, "unsorted.bam")
      header = bam_header
      HTS::Bam.open(path, "wb", build_index: true) do |bam|
        bam.write_header(header)
        bam << bam_record(header, 300)
        silence_stderr { assert_raises(HTS::Bam::WriteError) { bam << bam_record(header, 100) } }
      end
      refute File.exist?("#{path}.bai")
    end
  end

  def test_unsorted_bcf_does_not_save_index
    Dir.mktmpdir do |dir|
      path = File.join(dir, "unsorted.bcf")
      header = bcf_header
      HTS::Bcf.open(path, "wb", build_index: true) do |bcf|
        bcf.write_header(header)
        bcf << bcf_record(header, 300)
        silence_stderr { assert_raises(HTS::Bcf::WriteError) { bcf << bcf_record(header, 100) } }
      end
      refute File.exist?("#{path}.csi")
    end
  end

  def test_bgzf_vcf_rejects_revisiting_a_contig
    Dir.mktmpdir do |dir|
      path = File.join(dir, "revisited.vcf.gz")
      header = bcf_header
      HTS::Bcf.open(path, "wz", build_index: true) do |vcf|
        vcf.write_header(header)
        vcf << bcf_record(header, 100, rid: 1)
        vcf << bcf_record(header, 100)
        assert_raises(HTS::Bcf::WriteError) { vcf << bcf_record(header, 300, rid: 1) }
      end
      refute File.exist?("#{path}.csi")
    end
  end

  def test_index_save_failure_closes_the_output
    Dir.mktmpdir do |dir|
      path = File.join(dir, "out.bam")
      index = File.join(dir, "missing", "out.bai")
      header = bam_header
      bam = HTS::Bam.open(path, "wb", index:, build_index: true)
      bam.write_header(header)
      bam << bam_record(header, 100)

      silence_stderr { assert_raises(HTS::Bam::IndexError) { bam.close } }
      assert bam.closed?
      assert_nil bam.close
      refute File.exist?(index)
      HTS::Bam.open(path) { |reader| assert_equal [100], reader.map(&:pos) }
    end
  end

  private

  def bam_header = HTS::Bam::Header.parse("@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:1000\n")

  def bam_record(header, pos)
    HTS::Bam::Record.new(header, qname: "read#{pos}", tid: 0, pos:, cigar: "1M", seq: "A")
  end

  def bcf_header
    header = HTS::Bcf::Header.new
    header.append("##contig=<ID=chr1,length=1000>")
    header.append("##contig=<ID=chr2,length=1000>")
    header.sync
    header
  end

  def bcf_record(header, pos, rid: 0)
    record = HTS::Bcf::Record.new(header)
    record.rid = rid
    record.pos = pos
    record.alleles = %w[A C]
    record
  end

  def indexed_positions(type, path, region, index: nil)
    type.open(path, index:) { |file| file.query(region).map(&:pos) }
  end
end
