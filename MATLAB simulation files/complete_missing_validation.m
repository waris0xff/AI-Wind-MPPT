function complete_missing_validation
% GROUP 18 | Supplemental checks for professor's deliverables.
% Run ONLY inside a COPY of Group18_AI_MPPT_Submission.
% Requires the companion modified run_project.m to preserve trace CSVs.
% Does not retrain ANN or modify .slx models.
clc;
root=fileparts(mfilename('fullpath'));
outdir=fullfile(root,'Results');
tracedir=fullfile(outdir,'_temporary_traces');
if ~isfolder(outdir),mkdir(outdir);end
fprintf('GROUP 18 | CP CURVE + STEP SETTLING VALIDATION\n');

%% 1. ANALYTIC Cp law EXACTLY as embedded in the aerodynamic Simulink block.
rho=1.225; radius=1.1; area=pi*radius^2;
cpMax=0.43; lambdaOpt=7;
lambda=(0:0.01:18)';
Cp=cpMax.*max(0,1-((lambda-lambdaOpt)./lambdaOpt).^2);
[peakCp,iPeak]=max(Cp);
assert(abs(peakCp-0.43)<1e-12 && abs(lambda(iPeak)-7)<1e-12,'Cp optimum mismatch');
assert(all(Cp>=0) && all(Cp<=0.43+1e-12),'Cp bound violation');
assert(peakCp<16/27,'Cp must be below Betz theoretical limit');
% Mechanical-power versus torque consistency, excluding zero rotor speed.
vwind=7;omega=lambda.*vwind./radius;
Cq=zeros(size(lambda));positive=lambda>=1e-4;
Cq(positive)=Cp(positive)./lambda(positive);
Cq(~positive)=2*cpMax/lambdaOpt;
Tm=0.5*rho*area*radius*vwind^2.*Cq;
Ptorque=Tm.*omega;
Pideal=0.5*rho*area*vwind^3.*Cp;
relError=max(abs(Ptorque-Pideal)./max(1,abs(Pideal)));
assert(relError<1e-10,'Aerodynamic torque/power equation mismatch');
FT=table(lambda,Cp,'VariableNames',{'TipSpeedRatio','PowerCoefficient'});
writetable(FT,fullfile(outdir,'Cp_Curve_Data.csv'));
f=figure('Visible','off','Color','w','Position',[100 100 950 520]);
plot(lambda,Cp,'LineWidth',2,'Color',[0.09 0.39 0.67]);hold on;
plot(lambda(iPeak),peakCp,'o','MarkerSize',8,'MarkerFaceColor',[0.1 0.4 0.7]);
yline(16/27,'--','Betz limit (0.593)','Color',[0.42 0.42 0.42]);
xlabel('Tip-speed ratio, \lambda');ylabel('Power coefficient, C_p');
title('Turbine C_p(\lambda): analytic model-consistency check');
grid on;xlim([0 18]);ylim([0 0.65]);
text(7.3,0.44,'Model peak: C_p = 0.43 at \lambda = 7','Color',[0.15 0.15 0.15]);
set(gca,'Color','w','XColor',[0.12 0.12 0.12],'YColor',[0.12 0.12 0.12],'GridColor',[0.72 0.72 0.72]);
set(findall(f,'Type','text'),'Color',[0.12 0.12 0.12]);
exportgraphics(f,fullfile(outdir,'04_Cp_Curve_Validation.png'),'Resolution',220,'BackgroundColor','white');close(f);
fid=fopen(fullfile(outdir,'Cp_Validation.txt'),'w');
fprintf(fid,'Group 18 | Cp aerodynamic model check\n');
fprintf(fid,'Source: EXACT law from Simulink Wind Aerodynamic Model MATLAB Function block.\n');
fprintf(fid,'rho=%.3f kg/m^3, R=%.3f m, CpMax=%.2f, lambdaOpt=%.0f.\n',rho,radius,cpMax,lambdaOpt);
fprintf(fid,'Peak Cp %.5f at lambda %.2f; below Betz limit 16/27=%.5f.\n',peakCp,lambda(iPeak),16/27);
fprintf(fid,'Maximum relative torque-power consistency residual %.3g.\n',relError);
fprintf(fid,'PASS: internal analytic/numerical consistency checks.\n');
fprintf(fid,'LIMITATION: not independently validated against an empirical turbine curve or manufacturer data.\n');
fclose(fid);
fprintf('Cp check PASSED: CpMax %.3f at lambda %.1f; saved white-background graph.\n',peakCp,lambda(iPeak));

%% 2. Tracking-speed check against EACH controller's own late-step reference.
% Metric: time from wind step until load power first enters and stays in a
% +/-5%% band around its own segment-end reference for >=0.30 s.
% Reference estimated from median power during last 0.50 s of each segment.
% This is settling relative to the observed final operating point; it is NOT
% time-to-global-MPP and does NOT directly prove AI superiority.
if ~isfolder(tracedir)
 error(['Traces missing: Results/_temporary_traces. Run modified run_project.m ' ...
        'from this working COPY, then re-run complete_missing_validation.']);
end
controllers={'Fixed072','PO','ANN'};
stepTimes=[10 14 18 21];segmentEnds=[14 18 21 24];
Rows={};
for k=1:numel(controllers)
    ctrl=controllers{k};
    file=fullfile(tracedir,['wind_steps_' ctrl '_trace.csv']);
    assert(isfile(file),'Missing wind-step trace: %s',file);
    A=readtable(file);
    t=double(A.Time_s);p=double(A.Pload_W);
    [t,ix]=unique(t,'last');p=p(ix);
    for j=1:numel(stepTimes)
        t0=stepTimes(j);tEnd=segmentEnds(j);
        refwin=(t>=tEnd-0.5 & t<=tEnd-0.05);
        assert(nnz(refwin)>=2,'Insufficient reference samples near %.1fs',tEnd);
        target=median(p(refwin));
        tol=max(0.05*abs(target),1); % +/-5%% or 1 W, whichever larger
        refSpread=(max(p(refwin))-min(p(refwin)))/max(1,abs(target));
        dt=(0:0.01:(tEnd-t0))';
        pc=interp1(t,p,t0+dt,'linear');
        settled=NaN;
        window=0.30;
        for ii=1:numel(dt)
            if dt(ii)+window>dt(end),break;end
            jj=(dt>=dt(ii))&(dt<=dt(ii)+window);
            % require that signal REMAINS in band until end of segment.
            rest=(dt>=dt(ii));
            if all(abs(pc(rest)-target)<=tol) && all(abs(pc(jj)-target)<=tol)
                settled=dt(ii);break;
            end
        end
        if refSpread>0.05
            status='UNSTEADY_REFERENCE';settled=NaN;
        elseif isnan(settled)
            status='NOT_SETTLED';
        else
            status='SETTLED';
        end
        Rows(end+1,:)={ctrl,t0,tEnd,target,tol,refSpread,settled,status}; %#ok<AGROW>
    end
end
R=cell2table(Rows,'VariableNames',{'Controller','WindStepTime_s','SegmentEnd_s', ...
    'FinalReferencePower_W','BandHalfWidth_W','LateWindowSpreadFraction', ...
    'SettlingTime_s','Assessment'});
writetable(R,fullfile(outdir,'Tracking_Speed.csv'));

f=figure('Visible','off','Color','w','Position',[80 80 1120 620]);
tiledlayout(2,1);
plotColors=[0.09 0.39 0.67;0.76 0.32 0.10;0.13 0.50 0.28];
nexttile;hold on;
for k=1:numel(controllers)
 A=readtable(fullfile(tracedir,['wind_steps_' controllers{k} '_trace.csv']));
 plot(A.Time_s,A.Pload_W,'LineWidth',1.1,'Color',plotColors(k,:),'DisplayName',controllers{k});
end
for j=1:numel(stepTimes),xline(stepTimes(j),'--','HandleVisibility','off');end
xlim([10 24]);grid on;legend('Location','best');
ylabel('Load power (W)');title('Wind-step power response after 10 s');
nexttile;hold on;
for k=1:numel(controllers)
 r=R(strcmp(R.Controller,controllers{k}),:);
 y=r.SettlingTime_s;
 plot(r.WindStepTime_s,y,'o-','LineWidth',1.4,'MarkerSize',7,'Color',plotColors(k,:),'DisplayName',controllers{k});
end
xticks(stepTimes);xlim([9.5 21.5]);grid on;legend('Location','best');
ylabel('Settling time (s)');xlabel('Wind-change time (s)');
title('Settling to each controller''s own late-step power (NaN = not settled)');
ax=findall(f,'Type','axes');
set(ax,'Color','w','XColor',[0.12 0.12 0.12],'YColor',[0.12 0.12 0.12],'GridColor',[0.72 0.72 0.72]);
set(findall(f,'Type','legend'),'Color','w','TextColor',[0.12 0.12 0.12]);
exportgraphics(f,fullfile(outdir,'05_Tracking_Speed.png'),'Resolution',220,'BackgroundColor','white');close(f);

fid=fopen(fullfile(outdir,'Tracking_Method.txt'),'w');
fprintf(fid,'TRACKING SPEED - defined operationally as LOAD-POWER SETTLING TIME, not time to true MPP.\n');
fprintf(fid,'For each step t0=10,14,18,21 s, analyze through next wind change/end.\n');
fprintf(fid,'Reference is median load power over final 0.5 s, excluding final 0.05 s.\n');
fprintf(fid,'A settled response remains within +/-5%% (minimum +/-1 W) of that reference through segment end.\n');
fprintf(fid,'If reference has >5%% peak-to-peak variation, mark UNSTEADY_REFERENCE.\n');
fprintf(fid,'If not settled, mark NOT_SETTLED (NaN); do not assign a fabricated time.\n');
fprintf(fid,'This checks observed power stabilization only, not maximum-power convergence.\n');
fprintf(fid,'Transient plots may need additional testing if responses remain unsettled.\n');
fclose(fid);
fprintf('\nTRACKING SPEED SUMMARY:\n');
disp(R(:,{'Controller','WindStepTime_s','SettlingTime_s','Assessment'}));
fprintf('Saved results to %s\n',outdir);
fprintf('IMPORTANT: These tests are model checks only, not empirical Cp validation or proof of global MPPT.\n');
end
