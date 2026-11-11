classdef TestPhotodiodeAnalysis < matlab.unittest.TestCase
    % analyze_aot_ephys_photodiode: recorded trigger pulses paired with the
    % photodiode flashes of a synthetic two-channel recording of a short run.
    methods (Test)
        function pairsEveryMovieOnsetWithItsFlash(tc)
            f=TestPhotodiodeAnalysis.fixture();
            report=ephys.photodiodeReport(f.photodiode,f.trigger,f.sample_rate_hz, ...
                struct2table(f.markers),f.config,struct());
            tc.verifyEqual(report.status,"complete");
            tc.verifyEmpty(report.issues);
            tc.verifyEqual(report.summary.paired_count,8);
            tc.verifyEqual(report.summary.onset_count,8);
            tc.verifyTrue(all(string({report.onsets.status})=="paired"));
            tc.verifyEqual([report.onsets.delta_s]',f.delta_true,'AbsTol',3e-4);
            tc.verifyEqual(report.summary.median_s,median(f.delta_true),'AbsTol',3e-4);
            tc.verifyEqual(report.summary.median_refreshes,60*report.summary.median_s,'AbsTol',1e-9);
            tc.verifyEqual(report.summary.beyond_reference_count,0);
            tc.verifyEqual(report.summary.picture_after_flip_median_s, ...
                .0077-median(f.delta_true),'AbsTol',3e-4);
            tc.verifyEqual(report.summary.lit_duration_median_s,2.5,'AbsTol',1e-3);
            % The jitter pattern alone gives a slope well below 1 ms/min.
            tc.verifyLessThan(abs(report.summary.drift_ms_per_min),1);
            a=report.alignment;
            tc.verifyEqual([a.matched_count a.missing_count a.extra_count],[12 0 0]);
            tc.verifyEqual(a.drift_ppm,30,'AbsTol',5);
            tc.verifyTrue(all(string({report.blanks.status})=="blank_ok"));
            tc.verifyEqual([report.trigger.low_class_count report.trigger.high_class_count],[2 10]);
            tc.verifyEqual([report.trigger.positive_count report.trigger.negative_count],[11 1]);
            tc.verifyTrue(all(string({report.onsets.waveform_check})=="ok"));
            tc.verifyEqual(report.trigger.width_median_s,100/48000,'AbsTol',1.5/f.sample_rate_hz);
            tc.verifyEqual(report.photodiode.movie_flash_count,8);
            tc.verifyEqual(report.photodiode.threshold,.5,'AbsTol',.02);
            tc.verifyFalse(report.photodiode.suspected_inverted);
            text=evalc('ephys.printPhotodiodeReport(report)');
            tc.verifySubstring(text,'PHOTODIODE TIMING');
            tc.verifySubstring(text,'Movie onsets paired: 8/8.');
            tc.verifySubstring(text,'Issues: none.');
        end
        function reportsMissingAndUnexpectedEvents(tc)
            f=TestPhotodiodeAnalysis.fixture('DropFlash',4,'FlashAtBlank',3, ...
                'DropPulse',7,'ExtraPulseAt',31.5);
            report=ephys.photodiodeReport(f.photodiode,f.trigger,f.sample_rate_hz, ...
                struct2table(f.markers),f.config,struct());
            tc.verifyEqual(report.status,"problems");
            statuses=string({report.onsets.status}); trials=[report.onsets.trial_nr];
            tc.verifyEqual(statuses(trials==4),"no_flash");
            tc.verifyEqual(statuses(trials==7),"no_trigger");
            tc.verifyEqual(sum(statuses=="paired"),6);
            tc.verifyEqual(report.summary.paired_count,6);
            blankStatus=string({report.blanks.status}); blankTrials=[report.blanks.trial_nr];
            tc.verifyEqual(blankStatus(blankTrials==3),"flash_at_blank");
            tc.verifyEqual(blankStatus(blankTrials==6),"blank_ok");
            tc.verifyEqual([report.alignment.missing_count report.alignment.extra_count],[1 1]);
            % The flash of the onset without a pulse is found at its predicted time.
            tc.verifyTrue(isfinite(report.onsets(trials==7).photodiode_s));
            tc.verifyEmpty(report.unexpected_flash_s);
            tc.verifyEqual(report.photodiode.movie_flash_count,8);
            for expected=["no recorded pulse","match no logged","no flash","no trigger","at a blank"]
                tc.verifyTrue(any(contains(report.issues,expected)),expected);
            end
            % Unpaired onsets keep unknown values rather than substitutes.
            tc.verifyTrue(all(isnan([report.onsets(statuses~="paired").delta_s])));
            text=evalc('ephys.printPhotodiodeReport(report)');
            tc.verifySubstring(text,'Movie onsets paired: 6/8.');
            tc.verifySubstring(text,'Issues:');
        end
        function invertedPhotodiodeIsSuspectedAndHandled(tc)
            f=TestPhotodiodeAnalysis.fixture('InvertSignal',true);
            markers=struct2table(f.markers);
            report=ephys.photodiodeReport(f.photodiode,f.trigger,f.sample_rate_hz, ...
                markers,f.config,struct());
            tc.verifyTrue(report.photodiode.suspected_inverted);
            tc.verifyEqual(report.summary.paired_count,0);
            tc.verifyTrue(any(contains(report.issues,"inverted")));
            report=ephys.photodiodeReport(f.photodiode,f.trigger,f.sample_rate_hz, ...
                markers,f.config,struct('Invert',true));
            tc.verifyEqual(report.status,"complete");
            tc.verifyEqual(report.summary.paired_count,8);
            tc.verifyFalse(report.photodiode.suspected_inverted);
            tc.verifyEqual([report.photodiode.dark_level report.photodiode.lit_level],[.9 .1],'AbsTol',.02);
            tc.verifyEqual([report.onsets.delta_s]',f.delta_true,'AbsTol',3e-4);
        end
        function edgeAndPulseDetectorsInterpolateBetweenSamples(tc)
            fs=1000; x=.2*ones(400,1); x(101)=.4; x(102:200)=1; x(201)=.5;
            edges=ephys.photodiodeEdges(x,fs,.6);
            tc.verifyEqual(edges.rising_s,(100+(.6-.4)/(1-.4))/fs,'AbsTol',1e-12);
            tc.verifyEqual(edges.falling_s,(199+(1-.6)/(1-.5))/fs,'AbsTol',1e-12);
            tc.verifyNumElements(edges.segments,1);
            tc.verifyEqual(edges.segments.duration_s,edges.falling_s-edges.rising_s,'AbsTol',1e-12);
            % The automatic threshold lies midway between the two levels.
            auto=ephys.photodiodeEdges(x,fs);
            tc.verifyEqual(auto.threshold,.6,'AbsTol',1e-9);
            tc.verifyEqual([auto.dark_level auto.lit_level],[.2 1]);
            tc.verifyEqual(auto.rising_s,edges.rising_s,'AbsTol',1e-12);
            % A dip inside the hysteresis band is not an edge; a deeper one is.
            y=x; y(150)=.55;
            tc.verifyNumElements(ephys.photodiodeEdges(y,fs,.6).segments,1);
            y(150)=.3;
            tc.verifyNumElements(ephys.photodiodeEdges(y,fs,.6).segments,2);
            % An inverted signal gives the same edges; levels stay in its units.
            inverted=ephys.photodiodeEdges(-x,fs,[],true);
            tc.verifyEqual(inverted.rising_s,edges.rising_s,'AbsTol',1e-12);
            tc.verifyEqual([inverted.dark_level inverted.lit_level],[-.2 -1],'AbsTol',1e-12);
            tc.verifyTrue(inverted.inverted);

            fs=48000; t=zeros(20000,1);
            t(1001:1100)=.16;                       % high class, positive
            t(5001:5100)=-.08; t(5101:5150)=.06;    % low class, negative, AC undershoot
            [pulses,threshold]=ephys.triggerPulses(t,fs);
            tc.verifyEqual(threshold,.04,'AbsTol',1e-12);
            tc.verifyNumElements(pulses,2);
            tc.verifyEqual(pulses(1).time_s,(999+.25)/fs,'AbsTol',1e-12);
            tc.verifyEqual([pulses.polarity],[1 -1]);
            tc.verifyEqual([pulses.amplitude],[.16 .08],'AbsTol',1e-12);
            tc.verifyEqual([pulses.width_s],[100 100]/fs,'AbsTol',1e-12);
            tc.verifyEqual(pulses(2).end_s,5149/fs,'AbsTol',1e-12);
            tc.verifyError(@() ephys.triggerPulses(zeros(10,1),fs),'ephys:TriggerThreshold');
        end
        function alignmentHandlesOffsetDriftMissingAndExtra(tc)
            logged=1000+[0 5 8.6 12.2 15.8 19.4 23 26.6 30.2 33.8 37.4 45]';
            recorded=2+(logged-1000)*(1+50e-6);
            recorded(5)=[]; recorded=sort([recorded;31.5]);
            a=ephys.alignRecordedPulses(recorded,logged,.1);
            tc.verifyEqual(a.status,[repmat("matched",4,1);"missing";repmat("matched",7,1)]);
            tc.verifyEqual([a.matched_count a.missing_count a.ambiguous_count a.extra_count],[11 1 0 1]);
            tc.verifyEqual(a.extra,find(recorded==31.5));
            tc.verifyEqual(a.drift_ppm,50,'AbsTol',1);
            tc.verifyEqual(a.offset_s,2,'AbsTol',1e-9);
            tc.verifyLessThan(a.residual_max_s,1e-9);
            tc.verifyEqual(recorded(a.recorded_index(a.status=="matched")), ...
                2+(logged(a.status=="matched")-1000)*(1+50e-6),'AbsTol',1e-12);
            % The recording started after the first two pulses.
            b=ephys.alignRecordedPulses(recorded(3:end),logged,.1);
            tc.verifyEqual(b.status(1:2),["missing";"missing"]);
            tc.verifyEqual(b.matched_count,9);
            tc.verifyEqual(b.drift_ppm,50,'AbsTol',1);
            % Two recorded pulses within 5 ms of one logged pulse are ambiguous,
            % not chosen; one 20 ms away is resolved by the fit and left as extra.
            c=ephys.alignRecordedPulses(sort([recorded;recorded(2)+.003]),logged,.1);
            tc.verifyEqual(c.status(2),"ambiguous");
            tc.verifyEqual([c.ambiguous_count c.extra_count],[1 3]);
            e=ephys.alignRecordedPulses(sort([recorded;recorded(2)+.02]),logged,.1);
            tc.verifyEqual(e.status(2),"matched");
            tc.verifyEqual(e.extra_count,2);
            % Nothing recorded: everything is missing, nothing is invented.
            d=ephys.alignRecordedPulses([],logged,.1);
            tc.verifyEqual(d.missing_count,12);
            tc.verifyTrue(all(isnan(d.recorded_index)));
        end
        function scriptReadsRecordingsAndWritesTheReport(tc)
            f=TestPhotodiodeAnalysis.fixture();
            folder=tempname; mkdir(folder);
            guard=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
            stem='sub-001_ses-01_run-08_task-video';
            TestPhotodiodeAnalysis.writeRun(folder,stem,f);
            TestPhotodiodeAnalysis.writeText(fullfile(folder,[stem '_manifest.json']), ...
                jsonencode(struct('measured_ifi_s',1/59.9)));
            wav=fullfile(folder,'recording.wav');
            audiowrite(wav,[f.photodiode f.trigger],f.sample_rate_hz);
            text=evalc('report=analyze_aot_ephys_photodiode(wav,folder);');
            tc.verifySubstring(text,'PHOTODIODE TIMING');
            tc.verifySubstring(text,'Movie onsets paired: 8/8.');
            tc.verifyEqual(report.summary.paired_count,8);
            tc.verifyEqual(report.summary.refresh_interval_s,1/59.9,'AbsTol',1e-12);
            tc.verifyEqual(report.run_id,string(stem));
            for name=["_photodiode_onsets.tsv","_photodiode.json","_photodiode.pdf"]
                tc.verifyTrue(isfile(fullfile(folder,stem+name)),name);
            end
            saved=jsondecode(fileread(fullfile(folder,[stem '_photodiode.json'])));
            tc.verifyEqual(saved.summary.paired_count,8);
            tc.verifyEqual(string(saved.recording.source),string(wav));
            rows=readtable(fullfile(folder,[stem '_photodiode_onsets.tsv']), ...
                'FileType','text','Delimiter','\t');
            tc.verifyEqual(height(rows),8);
            tc.verifyEqual(rows.delta_s,f.delta_true,'AbsTol',3e-4);
            % A text export with a time column, then a struct; no files written.
            csv=fullfile(folder,'recording.csv');
            time=(0:numel(f.trigger)-1)'/f.sample_rate_hz;
            writematrix([time f.photodiode f.trigger],csv);
            report=analyze_aot_ephys_photodiode(csv,folder,'TimeColumn',1, ...
                'PhotodiodeChannel',2,'TriggerChannel',3,'Output',"",'Print',false);
            tc.verifyEqual(report.summary.paired_count,8);
            tc.verifyEqual(report.recording.sample_rate_hz,f.sample_rate_hz,'AbsTol',1e-6);
            tc.verifyEmpty(fieldnames(report.files));
            recording=struct('photodiode',f.photodiode,'trigger',f.trigger, ...
                'sample_rate_hz',f.sample_rate_hz);
            report=analyze_aot_ephys_photodiode(recording,folder,'Output',"",'Print',false);
            tc.verifyEqual(report.summary.median_s,median(f.delta_true),'AbsTol',3e-4);
            tc.verifyError(@() analyze_aot_ephys_photodiode(csv,folder,'Output',"",'Print',false), ...
                'ephys:Recording');   % no sample rate for a text file
            tc.verifyError(@() analyze_aot_ephys_photodiode(recording,tempname), ...
                'ephys:RunFolder');
        end
        function runIsFoundFromItsIdentifiers(tc)
            % As for run_aot_ephys(1,1,8,1): the newest date with that output
            % folder under the site's output root, unless 'Date' picks one.
            f=TestPhotodiodeAnalysis.fixture();
            settings=ephys.readYaml(testSite());
            root=string(settings.paths.output_root);
            runId="sub-001_ses-01_run-08_task-video_record-01";
            folders=fullfile(root,["2026-11-10";"2026-11-11"],runId);
            replaced=fullfile(root,"2026-11-12",runId+"_replaced-101500");
            guard=onCleanup(@() TestPhotodiodeAnalysis.removeRuns([folders;replaced])); %#ok<NASGU>
            for folder=folders'
                mkdir(folder); TestPhotodiodeAnalysis.writeRun(folder,char(runId),f);
            end
            mkdir(replaced);   % a renamed folder never matches
            recording=struct('photodiode',f.photodiode,'trigger',f.trigger, ...
                'sample_rate_hz',f.sample_rate_hz);
            text=evalc(['report=analyze_aot_ephys_photodiode(recording,1,1,8,1,' ...
                '''Site'',testSite(),''Output'',"");']);
            tc.verifyEqual(report.run_folder,folders(2));
            tc.verifySubstring(text,'also recorded on 2026-11-10');
            tc.verifyEqual(report.summary.paired_count,8);
            report=analyze_aot_ephys_photodiode(recording,1,1,8,1,'Site',testSite(), ...
                'Date',"2026-11-10",'Output',"",'Print',false);
            tc.verifyEqual(report.run_folder,folders(1));
            tc.verifyError(@() analyze_aot_ephys_photodiode(recording,1,1,8,1,'Site',testSite(), ...
                'Date',"2026-11-12",'Output',"",'Print',false),'ephys:RunOutputDate');
            tc.verifyError(@() analyze_aot_ephys_photodiode(recording,1,1,8,2,'Site',testSite(), ...
                'Output',"",'Print',false),'ephys:RunOutputMissing');
            tc.verifyError(@() analyze_aot_ephys_photodiode(recording,1,1,'Site',testSite()), ...
                'ephys:RunIdentity');
            % The folder form still works.
            report=analyze_aot_ephys_photodiode(recording,folders(1),'Output',"",'Print',false);
            tc.verifyEqual(report.run_folder,folders(1));
        end
        function bdfChannelsAreReadByLabelOrIndex(tc)
            folder=tempname; mkdir(folder);
            guard=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
            fs=16; n=3*fs;
            eeg=round(1000*sin((1:n)'/3)); eeg(5)=-2^23; eeg(6)=2^23-1;
            photo=(0:n-1)'*1000-20000;
            status=bitor(2^16+2^20,[zeros(10,1);7*ones(5,1);zeros(n-15,1)]);
            path=fullfile(folder,'run.bdf');
            % A partial record at the end, as when a recording is stopped.
            writeTestBdf(path,["A1","Photo","Status"],fs,[eeg photo status], ...
                [-2^23 2^23-1;-262144 262143;-2^23 2^23-1],uint8(1:20));
            r=ephys.readBdf(path,["photo","Status"]);
            tc.verifyEqual(r.labels,["A1","Photo","Status"]);
            tc.verifyEqual(r.channels,["Photo","Status"]);
            tc.verifyEqual([r.sample_rate_hz r.record_count r.record_s],[fs 3 1]);
            tc.verifyEqual(r.start,"11.11.2616.08.41");
            % Photo maps -2^23..2^23-1 onto -262144..262143 (one count = 1/32).
            tc.verifyEqual(r.data(:,1),(photo+2^23)*(2*262144-1)/(2^24-1)-262144,'AbsTol',1e-6);
            tc.verifyEqual(r.data(:,2),status);   % raw, with its flag bits
            r=ephys.readBdf(path,1);
            tc.verifyEqual(r.data,eeg);           % signed, including both extremes
            tc.verifyError(@() ephys.readBdf(path,"Erg1"),'ephys:RecordingChannel');
            tc.verifyError(@() ephys.readBdf(path,4),'ephys:RecordingChannel');
            other=fullfile(folder,'other.bdf');
            fid=fopen(other,'w'); fwrite(fid,zeros(1,512),'uint8'); fclose(fid);
            tc.verifyError(@() ephys.readBdf(other,1),'ephys:Recording');
        end
        function statusCodesBecomePulses(tc)
            % A code straight after another starts a new pulse; repeated
            % samples of one code are one pulse.
            codes=[0 0 3 3 3 0 0 4 4 2 2 0 5]';
            pulses=ephys.statusPulses(codes,1000);
            tc.verifyEqual([pulses.code],[3 4 2 5]);
            tc.verifyEqual([pulses.time_s],([3 8 10 13]-1.5)/1000,'AbsTol',1e-12);
            tc.verifyEqual([pulses.width_s],[3 2 2 1]/1000,'AbsTol',1e-12);
            tc.verifyTrue(all([pulses.polarity]==1));
            % Lines caught mid-change: a 2 before a 3, a 1 as a 3 falls, a 7
            % between a 5 and a 3. Each belongs to the code beside it.
            codes=[0 0 2 3 3 3 3 0 0 3 3 3 1 0 0 5 5 5 5 7 3 3 3 3 0]';
            pulses=ephys.statusPulses(codes,1000);
            tc.verifyEqual([pulses.code],[3 3 5 3]);
            tc.verifyEqual([pulses.time_s],([3 10 16 20]-1.5)/1000,'AbsTol',1e-12);
            tc.verifyEqual([pulses.width_s],[5 4 4 5]/1000,'AbsTol',1e-12);
            % With no settling time every code is its own pulse.
            tc.verifyEqual([ephys.statusPulses(codes,1000,0).code],[2 3 3 1 5 7 3]);
            tc.verifyEmpty(ephys.statusPulses(zeros(5,1),1000));
            tc.verifyError(@() ephys.statusPulses([0 1.5],1000),'ephys:TriggerSignal');
        end
        function bdfStatusIsPairedWithTheSerialBytesOfABothRun(tc)
            % A run with backend "both" recorded on BioSemi: the photodiode
            % and the serial bytes on the Status lines, no WAV channel.
            f=TestPhotodiodeAnalysis.fixture();
            f.config.markers.backend="both";
            [f,status,photo,fs,deltaTrue]=TestPhotodiodeAnalysis.serialRecording(f);
            folder=tempname; mkdir(folder);
            guard=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
            stem='sub-001_ses-01_run-08_task-video';
            TestPhotodiodeAnalysis.writeRun(folder,stem,f);
            bdf=fullfile(folder,'recording.bdf');
            % Flag bits above the trigger lines stay set throughout.
            writeTestBdf(bdf,["A1","Photo","Status"],fs, ...
                [zeros(numel(photo),1) round(photo) bitor(2^16+2^20,status)]);
            text=evalc('report=analyze_aot_ephys_photodiode(bdf,folder,''Output'',"");');
            tc.verifySubstring(text,'Trigger: serial bytes (trigger-line codes)');
            tc.verifySubstring(text,'Movie onsets paired: 8/8.');
            tc.verifyEqual(report.status,"complete");
            tc.verifyEmpty(report.issues);
            tc.verifyEqual(report.trigger.source,"serial");
            tc.verifyTrue(report.trigger.from_codes);
            tc.verifyEqual(report.trigger.code_mismatch_count,0);
            tc.verifyTrue(all(string({report.onsets.waveform_check})=="ok"));
            tc.verifyEqual(report.recording.sample_rate_hz,fs);
            tc.verifyEqual([report.alignment.matched_count report.alignment.missing_count ...
                report.alignment.extra_count],[12 0 0]);
            % Each edge lies within half a sample (about 0.25 ms) of the true time.
            tc.verifyEqual([report.onsets.delta_s]',deltaTrue,'AbsTol',1/fs);
            % The serial write follows the Flip by 7.9 ms (not the WAV's 7.7 ms).
            tc.verifyEqual(report.summary.picture_after_flip_median_s, ...
                .0079-report.summary.median_s,'AbsTol',1e-9);
            tc.verifyTrue(isnan(report.trigger.expected_width_s));
            % A wrong byte on the lines is reported.
            wrong=status; at=find(status==3,1);
            wrong(at:at+find(status(at:end)~=3,1)-2)=6;
            wrong(at-1)=2;   % with a mixed sample before it
            report=ephys.photodiodeReport(photo,wrong,fs,struct2table(f.markers),f.config, ...
                struct('TriggerSource',"serial",'TriggerCodes',true));
            tc.verifyEqual(report.trigger.code_mismatch_count,1);
            tc.verifySubstring(strjoin(report.issues," "),'differ from the logged serial code');
            % A WAV-only run has no serial bytes to pair with.
            f.config.markers.backend="wav";
            tc.verifyError(@() ephys.photodiodeReport(photo,status,fs, ...
                struct2table(f.markers),f.config,struct('TriggerSource',"serial", ...
                'TriggerCodes',true)),'ephys:TriggerSource');
        end
    end
    methods (Static)
        function f=fixture(varargin)
            % A short run on two clocks: 12 logged pulses (run start, 10 trials,
            % run end) with 2.5 s movies, recorded at 10 kHz on a clock that runs
            % 30 ppm fast and starts 2 s before the run. Each movie's light
            % precedes its trigger by about 9 ms (the picture one refresh late).
            p=inputParser;
            addParameter(p,'DropFlash',[]); addParameter(p,'FlashAtBlank',[]);
            addParameter(p,'DropPulse',[]); addParameter(p,'ExtraPulseAt',[]);
            addParameter(p,'InvertSignal',false);
            parse(p,varargin{:}); o=p.Results;
            fs=10000; t0=1000; pre=1; movie=2.5; post=.1; initial=5; final=5;
            kinds=["video","video","blank","video","video","blank","video","video","video","video"];
            onsetAt=t0+initial+pre+(0:numel(kinds)-1)'*(pre+movie+post);
            runEnd=onsetAt(end)+movie+post+final;
            rows=TestPhotodiodeAnalysis.marker(1,0,"run_start","run_start",t0,"","unknown");
            for k=1:numel(kinds)
                type="blank_onset"; file=""; condition="blank";
                if kinds(k)=="video"
                    type="video_onset";
                    if mod(k,2)==1, file=sprintf('%04d_fw.mp4',k); condition="forward";
                    else, file=sprintf('%04d_rv.mp4',k); condition="backward";
                    end
                end
                rows(end+1,1)=TestPhotodiodeAnalysis.marker(k+1,k,type,"video_onset", ...
                    onsetAt(k),file,condition); %#ok<AGROW>
            end
            rows(end+1,1)=TestPhotodiodeAnalysis.marker(numel(kinds)+2,0,"run_end","run_end", ...
                runEnd,"","unknown");
            recorded=@(logged) 2+(logged-t0)*(1+30e-6);
            n=round((recorded(runEnd)+3)*fs);
            trigger=zeros(n,1);
            width=round(100/48000*fs);
            for k=1:numel(rows)
                if rows(k).trial_nr>0&&isequal(o.DropPulse,rows(k).trial_nr), continue; end
                amplitude=.16; polarity=1;
                if any(rows(k).trigger_key==["run_start","run_end"]), amplitude=.08; end
                if rows(k).trigger_key=="run_end", polarity=-1; end
                start=round(recorded(rows(k).audio_start_getsecs)*fs)+1;
                trigger(start:start+width-1)=polarity*amplitude;
            end
            if ~isempty(o.ExtraPulseAt)
                start=round(o.ExtraPulseAt*fs)+1;
                trigger(start:start+width-1)=.16;
            end
            time=(0:n-1)'/fs;
            lit=false(n,1);
            deltaTrue=-.009+.0004*cos((1:numel(kinds))');
            for k=1:numel(kinds)
                flash=(kinds(k)=="video"&&~isequal(o.DropFlash,k))||isequal(o.FlashAtBlank,k);
                if ~flash, continue; end
                start=recorded(onsetAt(k))-deltaTrue(k);
                lit(time>=start&time<start+movie)=true;
            end
            photodiode=.1+.8*double(lit)+.01*sin(2*pi*1000*time);
            if o.InvertSignal, photodiode=1-photodiode; end
            f=struct('sample_rate_hz',fs,'markers',rows,'trigger',trigger, ...
                'photodiode',photodiode,'delta_true',deltaTrue(kinds=="video"), ...
                'config',struct('protocol',struct('video_duration_s',movie), ...
                    'markers',struct('wav',struct('max_sync_error_s',.002)), ...
                    'display',struct('expected_refresh_hz',60)));
        end
        function [f,status,photo,fs,deltaTrue]=serialRecording(f)
            % The fixture's run with serial bytes 0.2 ms after each WAV start,
            % recorded at 2048 Hz: codes on the trigger lines for 10 ms, and the
            % photodiode in BioSemi-like units. One WAV start is marked failed
            % while its byte went out, as a "both" run can log.
            codes=struct('run_start',1,'run_end',2,'video_onset',3,'blank_onset',4);
            for k=1:numel(f.markers)
                type=f.markers(k).event_type;
                f.markers(k).serial_code=codes.(type);
                f.markers(k).serial_write_getsecs=f.markers(k).audio_start_getsecs+.0002;
                f.markers(k).serial_status="complete";
            end
            f.markers(3).status="failed"; f.markers(3).cancellation_status="already_started";
            fs=2048; t0=1000;
            recorded=@(logged) 2+(logged-t0)*(1+30e-6);
            time=(0:ceil(recorded(f.markers(end).serial_write_getsecs)+3)*fs-1)'/fs;
            status=zeros(numel(time),1);
            for k=1:numel(f.markers)
                start=recorded(f.markers(k).serial_write_getsecs);
                status(time>=start&time<start+.01)=f.markers(k).serial_code;
            end
            lit=false(numel(time),1);
            video=find(string({f.markers.event_type})=="video_onset");
            deltaTrue=-.017+.0004*cos((1:numel(video))');
            for n=1:numel(video)
                start=recorded(f.markers(video(n)).serial_write_getsecs)-deltaTrue(n);
                lit(time>=start&time<start+2.5)=true;
            end
            photo=1e4+3e4*double(lit);
        end
        function row=marker(nr,trial,type,key,audio,file,condition)
            row=ephys.emptyMarker();
            row.event_id=string(sprintf('m%03d',nr)); row.marker_nr=nr;
            row.trial_id=string(sprintf('t%03d',trial)); row.trial_nr=trial;
            row.event_type=string(type); row.trigger_key=string(key);
            row.video_file=string(file); row.condition=string(condition);
            row.status="complete"; row.output_channel=2; row.waveform_samples=100;
            row.source_sample_rate_hz=22050; row.output_sample_rate_hz=48000;
            row.pulse_width_s=100/48000;
            row.audio_start_getsecs=audio; row.predicted_visual_getsecs=audio;
            row.planned_audio_getsecs=audio; row.associated_flip_getsecs=audio-.0077;
            row.audio_visual_delta_s=.0077;
        end
        function writeText(path,text)
            fid=fopen(path,'w'); fprintf(fid,'%s\n',text); fclose(fid);
        end
        function writeRun(folder,stem,f)
            % The two run files the analysis reads.
            writetable(struct2table(f.markers),fullfile(folder,[stem '_markers.tsv']), ...
                'FileType','text','Delimiter','\t');
            TestPhotodiodeAnalysis.writeText(fullfile(folder,[stem '_resolved_config.json']), ...
                jsonencode(f.config));
        end
        function removeRuns(folders)
            % Remove the run folders, then their date folders when empty.
            for folder=folders(:)'
                if isfolder(folder), rmdir(folder,'s'); end
                date=fileparts(folder);
                if isfolder(date)&&numel(dir(date))<=2, rmdir(date); end
            end
        end
    end
end
