function printPhotodiodeReport(report)
%PRINTPHOTODIODEREPORT Print the trigger/photodiode pairing of one run.
rule=repmat('=',1,78);
s=report.summary; a=report.alignment; p=report.photodiode; t=report.trigger;
fprintf('\n%s\n PHOTODIODE TIMING\n%s\n',rule,rule);
kind='WAV pulses'; estimate='the software audio-start estimate';
if isfield(t,'source')&&t.source=="serial"
    kind='serial bytes'; estimate='the byte reached the lines at its logged write time';
end
if isfield(t,'from_codes')&&t.from_codes, kind=[kind ' (trigger-line codes)']; end
fprintf('Recording: %.1f s at %g Hz. Trigger: %s, %d recorded, %d logged (matched %d, missing %d, extra %d', ...
    report.recording.duration_s,report.recording.sample_rate_hz,kind,t.pulse_count, ...
    report.markers.emitted,a.matched_count,a.missing_count,a.extra_count);
if isfinite(a.drift_ppm), fprintf('; clock drift %+.0f ppm',a.drift_ppm); end
fprintf(').\n');
fprintf('Photodiode: %d movie-length flash(es) (median %s lit, movie %.3f s), %d short; threshold %.3g between %.3g (dark) and %.3g (lit).\n', ...
    p.movie_flash_count,number(s.lit_duration_median_s,'%.3f s'), ...
    s.expected_lit_duration_s,p.short_flash_count,p.threshold,p.dark_level,p.lit_level);
fprintf('Movie onsets paired: %d/%d.',s.paired_count,s.onset_count);
if s.paired_count>0
    fprintf(' Trigger - light: median %+.2f ms (%+.2f refreshes), SD %s ms, range [%+.2f, %+.2f] ms, P95 |dev| %.2f ms; beyond median +/-%.3g ms: %d.\n', ...
        1000*s.median_s,s.median_refreshes,number(1000*s.stddev_s,'%.2f'), ...
        1000*s.min_s,1000*s.max_s,1000*s.p95_abs_dev_s,1000*s.reference_limit_s, ...
        s.beyond_reference_count);
    fprintf('Drift over the run: %s ms/min.',number(s.drift_ms_per_min,'%+.2f'));
    if isfinite(s.picture_after_flip_median_s)
        fprintf(' Light appeared %+.1f ms after the logged Flip time (median; assumes %s).', ...
            1000*s.picture_after_flip_median_s,estimate);
    end
    fprintf('\n');
    fprintf('Positive = trigger after the light. Use the median as the trigger-to-picture correction when the spread is acceptable.\n');
else
    fprintf('\n');
end
if isempty(report.issues)
    fprintf('Issues: none.\n');
else
    fprintf('Issues:\n');
    for k=1:numel(report.issues), fprintf('  - %s\n',report.issues(k)); end
end
fprintf('%s\n\n',rule);
end

function text=number(value,format)
text='n/a';
if isfinite(value), text=sprintf(format,value); end
end
