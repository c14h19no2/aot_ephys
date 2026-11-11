function files=writePhotodiodeReport(folder,stem,report)
%WRITEPHOTODIODEREPORT Save the pairing as a TSV, a JSON report and a one-page PDF.
% Returns the three file names. The run's own logs are not changed.
stem=string(stem);
files=struct('onsets_tsv',stem+"_photodiode_onsets.tsv", ...
    'report_json',stem+"_photodiode.json",'pdf',stem+"_photodiode.pdf");
rows=report.onsets;
writetable(struct2table(rows),fullfile(folder,files.onsets_tsv), ...
    'FileType','text','Delimiter','\t');
fid=fopen(fullfile(folder,files.report_json),'w');
assert(fid>0,'ephys:PhotodiodeReportWrite','Could not write %s',files.report_json);
guard=onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(report,'PrettyPrint',true));
clear guard

fig=figure('Visible','off','Color','w','Units','pixels', ...
    'Position',[100 100 1200 800],'IntegerHandle','off');
figureGuard=onCleanup(@() close(fig)); %#ok<NASGU>
annotation(fig,'rectangle',[0 0 1 1],'Color','white');
annotation(fig,'textbox',[.08 .9 .86 .07],'String',stem+" | Trigger - photodiode at movie onsets", ...
    'Interpreter','none','FontSize',16,'FontWeight','bold','Color',[.1 .1 .1],'EdgeColor','none');
s=report.summary;
paired=report.onsets(string({report.onsets.status})=="paired");
if isempty(paired)
    statsLine=sprintf('No paired onset (%d video onsets). %s',s.onset_count,strjoin(report.issues,' '));
else
    sd='n/a'; if isfinite(s.stddev_s), sd=sprintf('%.2f',1000*s.stddev_s); end
    statsLine=sprintf('N=%d/%d | median=%+.2f ms (%+.2f refreshes) | SD=%s ms | range=[%+.2f, %+.2f] ms | beyond median +/-%.3g ms: %d', ...
        s.paired_count,s.onset_count,1000*s.median_s,s.median_refreshes,sd, ...
        1000*s.min_s,1000*s.max_s,1000*s.reference_limit_s,s.beyond_reference_count);
end
annotation(fig,'textbox',[.08 .84 .86 .05],'String',statsLine, ...
    'Interpreter','none','FontSize',11,'Color',[.1 .1 .1],'EdgeColor','none');
top=axes(fig,'Position',[.08 .47 .86 .33],'FontSize',11,'Box','off','Color','white');
bottom=axes(fig,'Position',[.08 .13 .86 .24],'FontSize',11,'Box','off','Color','white');
if ~isempty(paired)
    times=[paired.trigger_s]; values=1000*[paired.delta_s];
    limitMs=1000*s.reference_limit_s; medianMs=1000*s.median_s;
    xBounds=[min(times) max(times)];
    if diff(xBounds)==0, xBounds=xBounds+[-.5 .5]; end
    xBounds=xBounds+[-1 1]*max(.5,.025*diff(xBounds));
    patch(top,xBounds([1 2 2 1]),medianMs+[-limitMs -limitMs limitMs limitMs], ...
        [.88 .93 .88],'EdgeColor','none','DisplayName',sprintf('median +/- %.3g ms',limitMs));
    hold(top,'on');
    conditions=string({paired.condition});
    groups=["forward","backward"]; colors=[.14 .39 .66;.73 .46 .05];
    for k=1:2
        ix=conditions==groups(k);
        if any(ix)
            scatter(top,times(ix),values(ix),34,colors(k,:),'o','LineWidth',1, ...
                'DisplayName',groups(k));
        end
    end
    other=~ismember(conditions,groups);
    if any(other)
        scatter(top,times(other),values(other),34,[.45 .45 .45],'s','LineWidth',1, ...
            'DisplayName','other');
    end
    yline(top,medianMs,'-','Color',[.3 .3 .3],'HandleVisibility','off');
    yline(top,0,':','Color',[.5 .5 .5],'HandleVisibility','off');
    xlim(top,xBounds);
    yBounds=[min([values medianMs-limitMs]) max([values medianMs+limitMs])];
    ylim(top,yBounds+[-1 1]*max(.1,.08*diff(yBounds)));
    xlabel(top,'Recorded trigger time (s)'); ylabel(top,'Trigger - light (ms)');
    legend(top,'Location','northeastoutside','Box','off','Interpreter','none');
    grid(top,'on'); top.GridAlpha=.15;
    histogram(bottom,values,'BinWidth',.25,'FaceColor',[.14 .39 .66],'EdgeColor','w');
    xlabel(bottom,'Trigger - light (ms)'); ylabel(bottom,'Onsets');
    grid(bottom,'on'); bottom.GridAlpha=.15;
else
    for ax=[top bottom]
        axis(ax,'off');
    end
    text(top,.5,.5,'No paired movie onset; nothing is substituted or simulated.', ...
        'Units','normalized','HorizontalAlignment','center','FontSize',14,'Color',[.1 .1 .1]);
end
footer={sprintf('Status: %s | %d issue(s) | positive = trigger edge after the photodiode edge', ...
    report.status,numel(report.issues)), ...
    'Both channels from one recording system; the software audio/Flip estimates are not used for the deltas.'};
annotation(fig,'textbox',[.08 .01 .86 .08],'String',footer, ...
    'Interpreter','none','FontSize',10,'Color',[.1 .1 .1],'EdgeColor','none');
destination=fullfile(folder,files.pdf);
if isfile(destination), delete(destination); end
exportgraphics(fig,destination,'ContentType','vector','BackgroundColor','white');
end
