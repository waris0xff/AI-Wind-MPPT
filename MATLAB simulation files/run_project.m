function run_project
% STAGE 17 | Final changing-wind check, NO RETRAINING and NO MODEL REBUILDING.
% MATLAB R2026b / Simulink / Simscape Electrical.
% Required prior files: WECS_S16_Fixed072.slx, WECS_S16_PO.slx,
% WECS_S16_ANN.slx and (for audit) stage16_results/physical_power_sweep.csv.
% Hypothetical 0.075 Wb PMSG; averaged-switch boost; simulation only.
% Existing .slx and Stage 16 results are never saved or overwritten.
clc;
root = fileparts(mfilename('fullpath'));
outdir = fullfile(root,'Results');
if ~isfolder(outdir), mkdir(outdir); end
traceDir=fullfile(outdir,'_temporary_traces');
if ~isfolder(traceDir), mkdir(traceDir); end
rep = fullfile(outdir,'Run_Log.txt');
fid=fopen(rep,'w');
assert(fid>0,'Cannot create report: %s',rep);
closer=onCleanup(@() fclose(fid)); %#ok<NASGU>
logmsg('GROUP 18 | FINAL AI WIND MPPT | REPRODUCIBLE DYNAMIC VALIDATION');
logmsg('Averaged-switch Simscape; hypothetical 0.075 Wb machine; not hardware validation.');
logmsg('Both adaptive controllers use Stage 16 startup duty 0.68 through 10 s.');
logmsg('Fixed072 starts at 0.72; energy comparisons start at t=10 s.');

models={'WECS_S16_Fixed072','WECS_S16_PO','WECS_S16_ANN'};
names={'Fixed072','PO','ANN'};
for im=1:numel(models)
    f=fullfile(root,'Models',[models{im} '.slx']);
    assert(isfile(f),'Missing %s. Copy this script into the folder where Stage 16 saved its .slx models.',f);
    load_system(f);
    assert(getSimulinkBlockHandle([models{im} '/PMSG Machine'])>0,'Missing PMSG in %s',models{im});
end
R=str2double(get_param([models{1} '/DC Load Resistor'],'R'));
assert(isfinite(R)&&R>0,'Invalid load resistance in Stage 16 fixed model');
logmsg('Loaded %d Stage 16 physical controller models; Rload=%.3f ohm.',numel(models),R);

% IMPORTANT: Stage 16 printed Ipk=80.00 repeatedly in training; this
% optional file audit checks whether the saved data also show such values.
trainingFile=fullfile(root,'Data','Training_Scan.csv');
trainingAudit='NOT AVAILABLE';
if isfile(trainingFile)
    try
        TT=readtable(trainingFile);
        assert(ismember('PeakI_A',TT.Properties.VariableNames), 'Missing PeakI_A column');
        p=double(TT.PeakI_A);
        high=p(isfinite(p)&p>=12);
        if ~isempty(high)
            trainingAudit='FLAGGED: stored training peak currents >= 12 A';
            logmsg('TRAINING CURRENT WARNING: %d/%d saved samples have peak current >=12A (min flagged %.3f A; max %.3f A).',numel(high),nnz(isfinite(p)),min(high),max(high));
        else
            trainingAudit='Saved scan peak-current values <12 A';
            logmsg('Training current CSV: %d finite samples, max %.3f A.',nnz(isfinite(p)),max(p));
        end
    catch ME
        trainingAudit=['AUDIT ERROR: ' ME.message];logmsg('Training data audit could not finish: %s',ME.message);
    end
else
    logmsg('TRAINING CURRENT DATA UNAVAILABLE: Data/Training_Scan.csv not found.');
end
logmsg('Training audit: %s',trainingAudit);

% Both profiles start identically for the first 10s. Values after 10s are
% deliberately in/near the trained-wind band; gust profile is time-varying.
Tend=24; tstep=[0;10;14;18;21;Tend];vstep=[6.90;6.90;7.30;6.70;7.40;7.40];
ts1=timeseries(vstep,tstep);ts1=setinterpmethod(ts1,'zoh');
tg=(0:0.10:Tend)';
vg=6.90+zeros(size(tg)); ix=tg>10;
q=tg(ix)-10;
vg(ix)=6.98+0.28*sin(2*pi*q/5.2)+0.12*sin(2*pi*q/1.7);
vg=max(6.60,min(7.50,vg));
ts2=timeseries(vg,tg);ts2=setinterpmethod(ts2,'linear');
profiles={ts1,ts2}; profileIds={'wind_steps','wind_gusts'};

% Row labels: profile/controller, energy, performance, extrema, power check,
% rotor and Cp, optional training-audit warning, overall simulation screen.
cols={'Profile','Controller','Epost10_J','Epost12_J','MeanPfinal4_W', ...
    'PeakIpost10_A','PeakIall_A','PeakVpost10_V','DutyMinPost10','DutyMaxPost10', ...
    'OmegaMinPost10','OmegaMaxPost10','CpMeanPost10','MechEpost10_J', ...
    'DeltaRotorKEpost10_J','PinEpost10_J','PoutVsPinFinalPct','ScreenPass','Issue'};
rec=cell(0,numel(cols));
for ip=1:numel(profiles)
    logmsg('\nPROFILE %d: %s (24 seconds)',ip,profileIds{ip});
    tp=profiles{ip};
    % Wind profile is defined directly in this runnable script.
    for im=1:numel(models)
        m=models{im};who=names{im};
        logmsg('  Running %-8s...',who);
        try
            inp=Simulink.SimulationInput(m);
            inp=inp.setVariable('s7_wind_profile',tp);
            inp=inp.setBlockParameter([m '/PMSG Machine'],'pm_flux_linkage','0.075');
            inp=inp.setModelParameter('StopTime',num2str(Tend),'ReturnWorkspaceOutputs','on','AlgebraicLoopMsg','error');
            so=sim(inp);
            [t,vout]=series(so,'s6_vout');
            vrect=aligned(so,'s6_vrect',t,'linear');
            iin=aligned(so,'s6c_iin',t,'linear');
            omega=aligned(so,'s7_omega',t,'linear');
            cp=aligned(so,'s7_cp',t,'linear');
            pm=aligned(so,'s7_pm',t,'linear');
            if strcmp(who,'Fixed072')
                duty=0.72+zeros(size(t));
            else
                duty=aligned(so,'s16_duty',t,'previous');
            end
            pout=vout.^2/R;pin=vrect.*iin;
            idx=t>=10; idx12=t>=12; last=t>=Tend-4;
            assert(nnz(idx)>=5 && nnz(last)>=5,'Insufficient samples in required time windows');
            ep=integralRange(t,pout,10,Tend);
            e12=integralRange(t,pout,12,Tend);
            ein=integralRange(t,pin,10,Tend);
            em=integralRange(t,pm,10,Tend);
            pmean=integralRange(t,pout,Tend-4,Tend)/4;
            inmean=integralRange(t,pin,Tend-4,Tend)/4;
            deltaKe=0.5*0.22*(omega(end)^2-interp1(t,omega,10,'linear')^2);
            Ipk=max(abs(iin(idx)));Iall=max(abs(iin));
            Vpk=max([abs(vout(idx));abs(vrect(idx))]);
            cmean=integralRange(t,cp,10,Tend)/(Tend-10);
            errPct=100*(pmean-inmean)/max(1,abs(inmean));
            valid=all(isfinite([t;vout;vrect;iin;omega;cp;pm;duty])) && ...
                Ipk<12 && Vpk<120 && max(omega)<155 && min(omega)>-0.01 && ...
                min(cp)>-0.001 && max(cp)<=0.431 && ...
                ep>0 && ein>0 && errPct<2 && ...
                min(duty(idx))>=0.59 && max(duty(idx))<=0.77;
            note='OK';if ~valid,note='Check electrical, aerodynamic or duty screening';end
            rec(end+1,:)={profileIds{ip},who,ep,e12,pmean,Ipk,Iall,Vpk, ...
                min(duty(idx)),max(duty(idx)),min(omega(idx)),max(omega(idx)), ...
                cmean,em,deltaKe,ein,errPct,valid,note}; %#ok<AGROW>
            % Trace CSV is decimated for file size; energy uses full-rate data.
            ixsave=unique([1;find(diff(t)>=0.05);(1:ceil(numel(t)/500):numel(t))';numel(t)]);
            ixsave=ixsave(ixsave>=1 & ixsave<=numel(t));
            tracetable=table(t(ixsave),vrect(ixsave),iin(ixsave),vout(ixsave), ...
                omega(ixsave),cp(ixsave),duty(ixsave),pout(ixsave),pin(ixsave),pm(ixsave), ...
                'VariableNames',{'Time_s','Vrect_V','Irect_A','Vload_V', ...
                'Omega_radps','Cp','AppliedDuty','Pload_W','Pdc_W','Pmech_W'});
            writetable(tracetable,fullfile(traceDir,[profileIds{ip} '_' who '_trace.csv']));
            logmsg('    E10-24=%8.2f J, E12-24=%8.2f J, Pfinal4=%7.2f W, Ipeak(10+)=%5.2f A, duty %.3f..%.3f [%s]', ...
                ep,e12,pmean,Ipk,min(duty(idx)),max(duty(idx)),ternary(valid,'PASS','SCREEN_FAIL'));
        catch ME
            rec(end+1,:)={profileIds{ip},who,nan,nan,nan,nan,nan,nan, ...
                nan,nan,nan,nan,nan,nan,nan,nan,nan,false,ME.message}; %#ok<AGROW>
            logmsg('    SIMULATION FAILED: %s',ME.message);
        end
    end
end
T=cell2table(rec,'VariableNames',cols);
writetable(T,fullfile(outdir,'Results.csv'));

logmsg('\nCOMPARISON SUMMARY (energy integrated only over 10..24 s):');
for ip=1:numel(profiles)
    ss=T(strcmp(T.Profile,profileIds{ip}),:);
    ixAnn=find(strcmp(ss.Controller,'ANN'),1);ixPo=find(strcmp(ss.Controller,'PO'),1);
    ixFix=find(strcmp(ss.Controller,'Fixed072'),1);
    if isempty(ixAnn)||isempty(ixPo)||isempty(ixFix)|| ...
        ~all(ss.ScreenPass([ixAnn ixPo ixFix]))
        logmsg('%s: INCOMPLETE; controller failure or physical screen failure',profileIds{ip});continue;
    end
    enAnn=ss.Epost10_J(ixAnn);enPo=ss.Epost10_J(ixPo);enFx=ss.Epost10_J(ixFix);
    logmsg('%s: ANN %.2fJ; PO %.2fJ; Fixed072 %.2fJ; vs PO %+.2f%%; vs Fixed072 %+.2f%%', ...
        profileIds{ip},enAnn,enPo,enFx,100*(enAnn/enPo-1),100*(enAnn/enFx-1));
end
logmsg('TRAINING CURRENT AUDIT: %s',trainingAudit);
logmsg('CONCLUSIONS: The comparison uses only simulation data. Do not claim hardware efficiency,');
logmsg('a global MPP, switching-transient validation, or an AI advantage when data do not show one.');
logmsg('Mechanical energy and delta rotor kinetic energy do NOT close the full electrical loss balance.');
logmsg('No retraining performed; original Stage 16 controller models and weights were not saved or altered.');

try
    f=figure('Visible','off','Color','w','Position',[100 100 1050 450]);
    tiledlayout(1,2);
    for ip=1:numel(profiles)
        nexttile;
        pp=T(strcmp(T.Profile,profileIds{ip}),:);
        bar(categorical(pp.Controller,{'Fixed072','PO','ANN'}),pp.Epost10_J);
        grid on;ylabel('Load energy, t=10..24 s (J)');
        title(strrep(profileIds{ip},'_',' '),'Interpreter','none');
    end
    exportgraphics(f,fullfile(outdir,'01_Energy_Comparison.png'),'Resolution',160);close(f);
catch ME
    logmsg('Energy-graph export failed: %s',ME.message);
end
try
    for ip=1:numel(profiles)
        f=figure('Visible','off','Color','w','Position',[60 60 1100 740]);
        tiledlayout(3,1);
        legendNames={};
        nexttile;hold on;
        for im=1:numel(names)
            ff=fullfile(traceDir,[profileIds{ip} '_' names{im} '_trace.csv']);
            if ~isfile(ff),continue;end
            A=readtable(ff);plot(A.Time_s,A.Pload_W,'LineWidth',1.1);legendNames{end+1}=names{im}; %#ok<AGROW>
        end
        ylabel('Load power (W)');title(strrep(profileIds{ip},'_',' '));grid on;
        if ~isempty(legendNames),legend(legendNames,'Location','best');end
        nexttile;hold on;
        for im=1:numel(names)
            ff=fullfile(traceDir,[profileIds{ip} '_' names{im} '_trace.csv']);if ~isfile(ff),continue;end
            A=readtable(ff);plot(A.Time_s,A.AppliedDuty,'LineWidth',1.1);
        end
        ylabel('Applied duty');ylim([0.59 0.77]);grid on;
        nexttile;hold on;
        for im=1:numel(names)
            ff=fullfile(traceDir,[profileIds{ip} '_' names{im} '_trace.csv']);if ~isfile(ff),continue;end
            A=readtable(ff);plot(A.Time_s,A.Omega_radps,'LineWidth',1.1);
        end
        ylabel('Rotor speed (rad/s)');xlabel('Time (s)');grid on;
        exportgraphics(f,fullfile(outdir,sprintf('%02d_%s_Response.png',ip+1,joinTitle(profileIds{ip}))),'Resolution',160);close(f);
    end
catch ME
    logmsg('Trace-graph export failed: %s',ME.message);
end
if isfolder(traceDir), rmdir(traceDir,'s'); end
requiredFigures={'01_Energy_Comparison.png','02_Wind_Steps_Response.png','03_Wind_Gusts_Response.png'};
for ix=1:numel(requiredFigures)
    assert(isfile(fullfile(outdir,requiredFigures{ix})), ...
        'Expected result figure not generated: %s',requiredFigures{ix});
end
assert(height(T)==6 && all(T.ScreenPass), 'Final verification FAILED: review Results/Run_Log.txt and Results/Results.csv');
logmsg('\nSTANDALONE PROJECT RUN PASSED. Results: %s',outdir);

    function logmsg(fmt,varargin)
        s=sprintf(fmt,varargin{:});fprintf('%s\n',s);fprintf(fid,'%s\n',s);
    end
end

function [t,x]=series(s,name)
q=s.get(name);
assert(isa(q,'timeseries'),'Signal %s missing; check Stage 16 model logging',name);
t=double(q.Time(:));x=double(q.Data(:));
assert(numel(t)==numel(x),'Non-scalar signal: %s',name);
[t,j]=unique(t,'last');x=x(j);
end
function x=aligned(s,name,t,method)
[ts,v]=series(s,name);[ts,ind]=unique(ts,'last');v=v(ind);
x=interp1(ts,v,t,method,'extrap');
end
function e=integralRange(t,v,a,b)
t=t(:);v=v(:);assert(a>=t(1)-1e-7&&b<=t(end)+1e-7,'Simulation does not cover integration interval');
inside=(t>a)&(t<b);
xx=[a;t(inside);b];yy=interp1(t,v,xx,'linear');
e=trapz(xx,yy);
end
function x=ternary(tf,a,b)
if tf,x=a;else,x=b;end
end

function s=joinTitle(id)
if strcmp(id,'wind_steps'),s='Wind_Steps';else,s='Wind_Gusts';end
end
