include { generate_standard_filename } from '../external/pipeline-Nextflow-module/modules/common/generate_standardized_filename/main.nf'

// Trim adapters from one FASTQ pair; the trimmed pair is shared by every selected aligner.
process trim_FASTQ_Cutadapt {
   container params.docker_image_cutadapt
   publishDir path: "${META.qc_output_dir}",
      pattern: "*.cutadapt.{log,json}",
      mode: 'copy',
      failOnError: false
   publishDir path: "${META.intermediate_output_dir}/${task.process.split(':')[-1].replace('_', '-')}",
      enabled: params.save_intermediate_files,
      pattern: "*.trimmed.R{1,2}.fastq.gz",
      mode: 'copy',
      failOnError: false

   ext log_dir: { "${META.log_dir_prefix}/${task.process.split(':')[-1].replace('_', '-')}" },
      log_dir_suffix: { "/${library}/${lane}" }

   input:
      val(META)
      tuple(val(library),
         val(header),
         val(lane),
         path(read1_fastq),
         path(read2_fastq)
         )

   output:
      tuple val(library),
         val(header),
         val(lane),
         path("${trimmed_read1_fastq}"),
         path("${trimmed_read2_fastq}"), emit: fastqs
      path("${text_report}"), emit: text_report
      path("${json_report}"), emit: json_report

   script:

   output_prefix = generate_standard_filename("Cutadapt-${params.cutadapt_version}", params.dataset_id, params.sample_id, [additional_information: "${library}-${lane}"])
   trimmed_read1_fastq = "${output_prefix}.trimmed.R1.fastq.gz"
   trimmed_read2_fastq = "${output_prefix}.trimmed.R2.fastq.gz"
   text_report = "${output_prefix}.cutadapt.log"
   json_report = "${output_prefix}.cutadapt.json"
   adapter_r2 = params.cutadapt_adapter_r2 ?: params.cutadapt_adapter

   """
   set -euo pipefail

   cutadapt \
      -j ${task.cpus} \
      -a '${params.cutadapt_adapter}' \
      -A '${adapter_r2}' \
      ${params.cutadapt_additional_args} \
      --json ${json_report} \
      -o ${trimmed_read1_fastq} \
      -p ${trimmed_read2_fastq} \
      ${read1_fastq} \
      ${read2_fastq} \
      > ${text_report}

   # Fail instead of sending an empty FASTQ pair to the aligners
   # zcat exits non-zero when head closes the pipe early, so its status is ignored
   if [ "\$({ zcat ${trimmed_read1_fastq} || true; } | head -n 10 | wc -l)" -eq 0 ]
   then
      echo "Cutadapt wrote zero read pairs for sample ${params.sample_id}, library ${library}, lane ${lane}." >&2
      exit 1
   fi
   """
   }

workflow trim_FASTQ_Cutadapt_workflow {
   trimming_tool_version = "Cutadapt-${params.cutadapt_version}"
   trimming_output_dir = "${params.output_dir_base_trimming}/${trimming_tool_version}"

   take:
      ich_samples
   main:
      trimming_meta = Channel.value([
         intermediate_output_dir: "${trimming_output_dir}/intermediate",
         log_dir_prefix: trimming_tool_version,
         qc_output_dir: "${trimming_output_dir}/QC"
         ])

      trim_FASTQ_Cutadapt(trimming_meta, ich_samples)
   emit:
      fastqs = trim_FASTQ_Cutadapt.out.fastqs
   }
