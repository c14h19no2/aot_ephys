function text = videoJudgmentInstruction(config)
%VIDEOJUDGMENTINSTRUCTION Instruction lines naming the forward/backward keys.
% The keys come from config.input, so the text follows a site's choice.
text = sprintf(['For each movie, press %s if it plays forward\n' ...
    'or %s if it plays backward,\nduring the movie or right after it.'], ...
    keyLabel(config.input.video_forward_key),keyLabel(config.input.video_backward_key));
end

function label = keyLabel(name)
% KbName names in capitals, with a space before ARROW (LeftArrow: LEFT ARROW).
label = regexprep(upper(char(string(name))),'(.)ARROW$','$1 ARROW');
end
