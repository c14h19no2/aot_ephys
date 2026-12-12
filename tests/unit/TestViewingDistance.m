classdef TestViewingDistance < matlab.unittest.TestCase
    % Eye-to-screen distance for the target movie angle (14.42 x 8.14 deg).
    methods (Test)
        function squarePixelsGiveTheTargetAngleOnBothAxes(tc)
            c=TestViewingDistance.config({30,16.875},1);
            v=ephys.viewingDistance(c);
            tc.verifyEqual(v.status,"ok");
            % The 16:9 movie fills the 1920 x 1080 window: 30 cm wide.
            tc.verifyEqual(v.movie_px(1),1920,'AbsTol',1e-9);
            tc.verifyEqual(v.movie_cm(1),30,'AbsTol',1e-9);
            tc.verifyEqual(v.distance_cm,15/tand(14.42/2),'RelTol',1e-3);
            tc.verifyEqual(v.size_deg,[14.42 8.14],'AbsTol',.01);
            tc.verifyLessThan(abs(diff(v.axis_distance_cm))/v.distance_cm,1e-3);
            [text,level]=ephys.viewingDistanceText(v);
            tc.verifyEqual(level,'note');
            tc.verifyTrue(contains(text,sprintf('%.1f cm',v.distance_cm)));
            tc.verifyTrue(contains(text,"14.42"));
        end
        function movieScaleShortensTheDistance(tc)
            full=ephys.viewingDistance(TestViewingDistance.config({30,16.875},1));
            half=ephys.viewingDistance(TestViewingDistance.config({30,16.875},.5));
            tc.verifyEqual(half.distance_cm,full.distance_cm/2,'RelTol',1e-9);
            tc.verifyEqual(half.size_deg,full.size_deg,'AbsTol',1e-9);
        end
        function screenAspectMismatchIsReported(tc)
            v=ephys.viewingDistance(TestViewingDistance.config({30,19},1));
            tc.verifyEqual(v.status,"ok");
            tc.verifyGreaterThan(abs(diff(v.axis_distance_cm)),1);
            [text,level]=ephys.viewingDistanceText(v);
            tc.verifyEqual(level,'warning');
            tc.verifyTrue(contains(text,"Check display.screen_size_cm"));
        end
        function missingSizesStayUnknown(tc)
            v=ephys.viewingDistance(TestViewingDistance.config([],1));
            tc.verifyEqual(v.status,"no_screen_size");
            tc.verifyTrue(isnan(v.distance_cm));
            [text,level]=ephys.viewingDistanceText(v);
            tc.verifyEqual(level,'warning');
            tc.verifyTrue(contains(text,"set display.screen_size_cm"));
            c=TestViewingDistance.config({30,16.875},1);
            c.stimulus.target_size_deg=[];
            v=ephys.viewingDistance(c);
            tc.verifyEqual(v.status,"no_target_size");
            tc.verifyEqual(ephys.viewingDistanceText(v),"");
            tc.verifyEqual(ephys.viewingDistance(struct()).status,"no_target_size");
        end
        function invalidSizesAreRejected(tc)
            for bad={{-1,10},{30},{30,NaN},{'30',10}}
                c=TestViewingDistance.config(bad{1},1);
                tc.verifyError(@() ephys.viewingDistance(c),'ephys:ScreenSize');
            end
            c=TestViewingDistance.config({30,16.875},1);
            for bad={{180,8},{14.42,0},{14.42}}
                c.stimulus.target_size_deg=bad{1};
                tc.verifyError(@() ephys.viewingDistance(c),'ephys:TargetSize');
            end
            v=struct('status',"invalid",'message',"bad value");
            [text,level]=ephys.viewingDistanceText(v);
            tc.verifyEqual(level,'error');
            tc.verifyTrue(contains(text,"bad value"));
        end
        function siteSummaryNeedsNoRunRequest(tc)
            folder=tempname; mkdir(folder);
            guard=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
            settings=ephys.readYaml(testSite());
            settings.display=rmfield(settings.display,'screen_size_cm');
            site=fullfile(folder,'site.yml');
            yaml.dumpFile(site,settings,'block');
            s=ephys.siteSummary(site);
            tc.verifyEqual(s.error,"");
            tc.verifyEqual(s.resolution_px,[1440 900]);
            tc.verifyEqual(s.refresh_hz,60);
            tc.verifyEqual(s.viewing.status,"no_screen_size");
            tc.verifyTrue(s.viewing.fixed);
            tc.verifyTrue(all(isnan(s.screen_size_cm)));
            [text,level]=ephys.viewingDistanceText(s.viewing);
            tc.verifyEqual(level,'warning');
            tc.verifyTrue(contains(text,"movie fills the window"));
            % At the fixed distance (60 cm) the movie covers the target angle:
            % 2 x d x tan(angle/2) cm, whatever the screen.
            settings.display.screen_size_cm={30,18.75};
            yaml.dumpFile(site,settings,'block');
            s=ephys.siteSummary(site);
            tc.verifyEqual(s.screen_size_cm,[30 18.75]);
            tc.verifyEqual(s.viewing.status,"ok");
            tc.verifyTrue(s.viewing.fixed);
            tc.verifyEqual(s.viewing.distance_cm,60);
            tc.verifyEqual(s.viewing.movie_cm,2*60*tand([14.42 8.14]/2),'AbsTol',1e-9);
            tc.verifyEqual(s.viewing.size_deg,[14.42 8.14],'AbsTol',1e-9);
            text=ephys.viewingDistanceText(s.viewing);
            tc.verifyTrue(contains(text,"60.0 cm, fixed"));
            settings.display.screen_size_cm={30};
            yaml.dumpFile(site,settings,'block');
            s=ephys.siteSummary(site);
            tc.verifyEqual(s.error,"");
            tc.verifyEqual(s.viewing.status,"invalid");
            tc.verifyTrue(contains(s.viewing.message,"screen_size_cm"));
            s=ephys.siteSummary(fullfile(folder,'missing.yml'));
            tc.verifyGreaterThan(strlength(s.error),0);
        end
        function fixedDistanceSizesMovieFixationAndPictures(tc)
            % display.viewing_distance_cm 60: the movie covers the target angle
            % at 60 cm on this screen (test site: 1440 x 900 px, 33.12 x 20.70 cm).
            [c,~]=ephys.loadConfig("video",fullfile(ephys.projectRoot(),'config','runs', ...
                'debug_blank.yml'),testSite(),false,"");
            tc.verifyEqual(c.display.viewing_distance_cm,60);
            pxPerCm=1440/33.12;
            expected=2*60*tand([14.42 8.14]/2)*pxPerCm;
            rect=ephys.movieRect(c,[1920 1080]);          % a 16:9 movie
            tc.verifyEqual(rect(3)-rect(1),expected(1),'RelTol',1e-3);
            tc.verifyEqual(rect(4)-rect(2),1080/1920*(rect(3)-rect(1)),'RelTol',1e-9);   % aspect kept
            tc.verifyEqual((rect(1:2)+rect(3:4))/2,[720 450],'AbsTol',1e-9);   % centred
            % A square picture fits the same area by its height.
            rect=ephys.movieRect(c,[500 500]);
            tc.verifyEqual(rect(4)-rect(2),expected(2),'RelTol',1e-3);
            % The fixation keeps its angles at 60 cm.
            g=ephys.fixationGeometry(c);
            tc.verifyEqual(g.dot_diameter_px, ...
                2*60*tand(c.stimulus.fixation.dot_diameter_deg/2)*pxPerCm,'RelTol',1e-3);
            % Too far for this screen: the movie would not fit.
            bad=c; bad.display.viewing_distance_cm=200;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:MovieGeometry');
            bad=c; bad.display.viewing_distance_cm=-1;
            tc.verifyError(@() ephys.validateConfig(bad),'ephys:ViewingDistance');
            % A Debug window is not the screen: it is filled, and the dialog says so.
            windowed=c; windowed.display.full_screen=false;
            rect=ephys.movieRect(windowed,[1920 1080]);
            tc.verifyEqual(rect(3)-rect(1),1440,'AbsTol',1e-9);
            v=ephys.viewingDistance(windowed);
            tc.verifyEqual(v.status,"windowed");
            tc.verifyTrue(contains(ephys.viewingDistanceText(v),"applies to full-screen runs"));
            % null: the movie fills the window as before.
            c.display.viewing_distance_cm=[];
            rect=ephys.movieRect(c,[1920 1080]);
            tc.verifyEqual(rect(3)-rect(1),1440,'AbsTol',1e-9);
        end
        function runDistanceOverridesTheYaml(tc)
            % 'ViewingDistance' (the dialog's Distance) replaces the YAML value
            % for one run, and the movie follows it.
            [c,~]=ephys.loadConfig("video",fullfile(ephys.projectRoot(),'config','runs', ...
                'debug_blank.yml'),testSite(),false,"");
            tc.verifyEqual(ephys.applyViewingDistance(c,[]).display.viewing_distance_cm,60);
            near=ephys.applyViewingDistance(c,50);
            tc.verifyEqual(near.display.viewing_distance_cm,50);
            v=ephys.viewingDistance(near);
            tc.verifyEqual(v.movie_cm,2*50*tand([14.42 8.14]/2),'AbsTol',1e-9);
            for bad={0,-5,Inf,"50",[50 60]}
                tc.verifyError(@() ephys.applyViewingDistance(c,bad{1}),'ephys:ViewingDistance');
            end
            % The dialog's site line at another distance.
            folder=tempname; mkdir(folder);
            guard=onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
            site=fullfile(folder,'site.yml');
            yaml.dumpFile(site,ephys.readYaml(testSite()),'block');
            s=ephys.siteSummary(site);
            tc.verifyEqual(s.viewing_distance_cm,60);
            s=ephys.siteSummary(site,80);
            tc.verifyEqual(s.viewing_distance_cm,80);
            tc.verifyEqual(s.viewing.distance_cm,80);
            tc.verifyTrue(contains(ephys.viewingDistanceText(s.viewing),"80.0 cm, fixed"));
            % The run argument is accepted by the request.
            request=ephys.resolveRunRequest(3,1,8,'Site',site,'ViewingDistance',45, ...
                'SubjectMap',"");
            tc.verifyEqual(request.options.ViewingDistance,45);
            request=ephys.resolveRunRequest(3,1,8,'Site',site,'SubjectMap',"");
            tc.verifyEmpty(request.options.ViewingDistance);
        end
        function runConfigurationIsValidated(tc)
            root=ephys.projectRoot();
            [c,~]=ephys.loadConfig("video",fullfile(root,'config','runs','debug_blank.yml'), ...
                testSite(),true,"");
            tc.verifyEqual(reshape(cell2mat(c.stimulus.target_size_deg),1,[]),[14.42 8.14]);
            ephys.validateConfig(c);
            c.display.screen_size_cm={0,10};
            tc.verifyError(@() ephys.validateConfig(c),'ephys:ScreenSize');
        end
    end
    methods (Static)
        function c=config(screen,scale)
            c=struct('display',struct('resolution_px',{{1920,1080}},'screen_size_cm',{screen}), ...
                'stimulus',struct('movie_scale',scale,'target_size_deg',{{14.42,8.14}}));
        end
    end
end
