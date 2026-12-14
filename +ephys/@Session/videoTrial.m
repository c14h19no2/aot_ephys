function videoTrial(obj,trialNr,movieName,preparedContext)
%VIDEOTRIAL Present pre-fixation, movie/blank, response and post-fixation in order.
% The forward/backward answer window is the response phase: it opens at the
% video's or blank's offset Flip and lasts up to protocol.video_response_s.
% Presses in it send a response trigger. A video's first one is its answer
% and ends the response phase at the next refresh; a video without one times
% out and gets the no-answer dot in the post-fixation. A video's response
% phase shows an arrow left and right of the fixation as a reminder. A
% blank's response phase has no arrows, always runs its full length and its
% presses are not scored. Presses during the video or blank are logged only.
    if isempty(preparedContext)
        context = obj.TrialContexts{trialNr};
        obj.prepareVideo(context,movieName);
    else
        context = preparedContext;
    end
    obj.CurrentContext = context;
    config = obj.Config;
    isBlank = movieName == "blank";
    % The blank plays a movie hidden (ephys.blankStandIn)
    % under the background, with a video trial's decoding and drawing work.
    hidden = isBlank && strlength(obj.BlankStandIn)>0;
    preFixationDuration = config.protocol.video_pre_fixation_s;
    plannedVideoOnset = NaN;
    % Pre-fixation: finish lookahead and reference Flips before drawing onset.
    if preFixationDuration > 0
        preFixationFlip = obj.fixationFlip(context,"pre_fixation",1,obj.NextTrialOnset, ...
            obj.fixationDiode(1));
        marker = [];
        if config.markers.fixation_onset_enabled
            marker = obj.Triggers.emit("fixation_onset",context, ...
                obj.markerFlip(preFixationFlip),NaN,"");
        end
        event = obj.Log.event(context,"pre_fixation_onset", ...
            "pre_fixation",preFixationFlip.stimulus_onset_getsecs,preFixationFlip);
        event.planned_onset_getsecs = obj.NextTrialOnset;
        if config.photodiode.enabled && config.photodiode.fixation_onset_enabled
            event.photodiode_transition = "on";
        end
        if ~isempty(marker)
            event.marker_event_id = marker.event_id;
        end
        obj.Log.updateLastEvent(event);
        plannedVideoOnset = preFixationFlip.stimulus_onset_getsecs+preFixationDuration;
        if preFixationFlip.photodiode_state == "on"
            % End the fixation pulse before preparing/drawing the video. The
            % ordinary path now holds fixation instead of refreshing it.
            offFlip = obj.fixationFlip(context,"pre_fixation",2,NaN,"off");
            event = obj.Log.event(context,"photodiode_off","pre_fixation", ...
                offFlip.stimulus_onset_getsecs,offFlip);
            event.photodiode_transition = "off";
            obj.Log.updateLastEvent(event);
        end
        % Finish blocking preparation before the audio reservation
        % deadline, leaving additional time for drawing the first frame.
        obj.prepareAhead(context,plannedVideoOnset-config.markers.wav.minimum_lead_s-2*obj.IFI);
        if obj.usesDeferredOnset() && ~obj.usesSteadyFlip()
            % Renew the macOS external sink's refresh anchor before drawing.
            audioLead = config.markers.wav.minimum_lead_s+2*obj.IFI;
            obj.repeatFixation(context,"pre_fixation",preFixationFlip, ...
                max(0,preFixationDuration-audioLead));
        end
        % Ordinary backends reserve as soon as drawing/preparation permits;
        % do not burn the available lead in a nominal-refresh waiting loop.
    end
    % Default: draw source frame zero (or blank) before reserving the common
    % onset. The remaining pre-fixation holds the front buffer; no reference
    % Flip or drawing command separates the WAV reservation from the prepared
    % Flip. display.steady_flip instead refreshes fixation every frame up to
    % the onset slot (steadyOnsetFlip).
    obj.checkQuit(context,"pre_fixation_end");
    eventType = "video_onset";
    phase = "video";
    if isBlank
        phase = "blank";
        eventType = "blank_onset";
        if ~config.markers.blank_enabled, eventType = ""; end
    end
    if obj.usesSteadyFlip() && preFixationDuration > 0
        [onsetFlip,onsetMarker,plannedVideoOnset] = obj.steadyOnsetFlip( ...
            context,"pre_fixation",preFixationFlip,phase,eventType,plannedVideoOnset);
    else
        [onsetFlip,onsetMarker,plannedVideoOnset] = obj.onsetFlip( ...
            context,phase,eventType,plannedVideoOnset);
    end
    if isBlank
        event = obj.Log.event(context,"blank_onset","blank", ...
            onsetFlip.stimulus_onset_getsecs,onsetFlip);
        if ~isempty(onsetMarker)
            event.marker_event_id = onsetMarker.event_id;
        end
        event.planned_onset_getsecs = plannedVideoOnset;
        if hidden
            obj.Player.start(onsetFlip.stimulus_onset_getsecs);
            event.detail = "Hidden blank movie: "+obj.BlankStandIn;
        end
        obj.Log.updateLastEvent(event);
    else
        obj.Player.start(onsetFlip.stimulus_onset_getsecs);
        event = obj.Log.event(context,"video_onset","video", ...
            onsetFlip.stimulus_onset_getsecs,onsetFlip);
        event.planned_onset_getsecs = plannedVideoOnset;
        event.planned_deadline_getsecs = ...
            onsetFlip.stimulus_onset_getsecs+config.protocol.video_duration_s;
        if config.photodiode.enabled
            event.photodiode_transition = "on";
        end
        event.marker_event_id = onsetMarker.event_id;
        obj.Log.updateLastEvent(event);
        playbackEvent = obj.Log.event(context,"playback_command","video", ...
            obj.Player.StartCommandTime,[]);
        playbackEvent.detail = "Display scheduling anchored to first displayed texture Flip; start completed at " + ...
            string(obj.Player.StartCommandCompletedTime);
        obj.Log.updateLastEvent(playbackEvent);
    end
    % No answer window during the video or blank: it opens at the offset.
    obj.JudgmentWindow = [NaN NaN];
    obj.WindowAnswered = false;
    obj.WindowScored = false;
    if ~isempty(onsetMarker)
        obj.Triggers.associate(onsetMarker.event_id,obj.markerFlip(onsetFlip));
    end
    % A synchronous scheduled Flip retains queued Q input until it returns.
    obj.checkQuit(context,phase);
    % Offset removes the last frame; post-fixation starts at that actual Flip.
    % Offsets are logged as events; no trigger marks them.
    plannedVideoOffset = onsetFlip.stimulus_onset_getsecs+config.protocol.video_duration_s;
    if hidden
        obj.repeatVideo(context,onsetFlip,config.protocol.video_duration_s,"blank");
    elseif isBlank
        obj.repeatFixation(context,"blank",onsetFlip,config.protocol.video_duration_s);
    else
        obj.repeatVideo(context,onsetFlip,config.protocol.video_duration_s);
    end
    % This flip removes the final movie frame; its timestamp defines offset.
    % The response phase (fixation) follows, then the post-fixation.
    responseDuration = config.protocol.video_response_s;
    afterPhase = "post_fixation";
    if responseDuration > 0, afterPhase = "response"; end
    % A video's response phase shows the response arrows from its first
    % frame, the offset, until the post-fixation (decideNoResponseFeedback).
    obj.ResponseCue = responseDuration > 0 && obj.scoresWindow(isBlank);
    offsetFlip = obj.fixationFlip(context,afterPhase,1,plannedVideoOffset,"off");
    if ~isBlank
        event = obj.Log.event(context,"video_offset",afterPhase, ...
            offsetFlip.stimulus_onset_getsecs,offsetFlip);
        event.planned_onset_getsecs = plannedVideoOffset;
        if config.photodiode.enabled
            event.photodiode_transition = "off";
        end
        obj.Log.updateLastEvent(event);
        obj.Player.stop();
        if string(config.playback.backend) == "native"
            value = obj.MovieCache.release(trialNr);
            value.trial_nr = trialNr;
            obj.NativeTrials = [obj.NativeTrials;value];
        end
    else
        if hidden
            obj.Player.stop();
            obj.MovieCache.release(trialNr);
        end
        obj.Log.event(context,"blank_offset",afterPhase, ...
            offsetFlip.stimulus_onset_getsecs,offsetFlip);
    end
    postFlip = offsetFlip;
    plannedEnd = offsetFlip.stimulus_onset_getsecs+responseDuration;
    if responseDuration > 0
        % The answer window: the response phase, from the offset Flip on.
        obj.JudgmentWindow = [offsetFlip.stimulus_onset_getsecs Inf];
        obj.WindowScored = obj.scoresWindow(isBlank);
        obj.repeatFixation(context,"response",offsetFlip,responseDuration);
        obj.decideNoResponseFeedback(context,"response",isBlank);
        if obj.WindowScored && obj.WindowAnswered
            % Answered: the post-fixation starts at the next refresh.
            plannedEnd = NaN;
        end
        postFlip = obj.fixationFlip(context,"post_fixation",1,plannedEnd,"off");
        if ~isfinite(plannedEnd), plannedEnd = postFlip.stimulus_onset_getsecs; end
    end
    % The answer window closes as the post-fixation begins.
    obj.JudgmentWindow(2) = postFlip.stimulus_onset_getsecs;
    event = obj.Log.event(context,"response_end","post_fixation", ...
        postFlip.stimulus_onset_getsecs,postFlip);
    event.planned_onset_getsecs = plannedEnd;
    if obj.WindowScored && obj.WindowAnswered
        event.detail = "Answered: the response phase ended at the answer";
    end
    obj.Log.updateLastEvent(event);
    if obj.NoResponseFeedback
        event = obj.Log.event(context,"no_response_feedback","post_fixation", ...
            postFlip.stimulus_onset_getsecs,postFlip);
        event.detail = "No forward/backward answer: feedback dot during the post-fixation";
        obj.Log.updateLastEvent(event);
    end
    obj.repeatFixation(context,"post_fixation",postFlip, ...
        config.protocol.video_post_fixation_s);
    obj.NoResponseFeedback = false;
    obj.WindowScored = false;
    obj.ResponseCue = false;
    obj.NextTrialOnset = postFlip.stimulus_onset_getsecs+config.protocol.video_post_fixation_s;
    % The next independently prepared native occurrence remains open.
end
