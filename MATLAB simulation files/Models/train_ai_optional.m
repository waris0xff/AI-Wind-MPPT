function train_ai_optional
% STAGE 16 | Consolidated physical-model sensorless ANN MPPT evaluation
% MATLAB R2026b; leaves the working Stage 7 .slx unchanged.
% Research simulation only: PMSG flux=0.075 Wb is a hypothetical redesign.
% Train independent labels from settled *output* power scans, not P&O.
% ANN observes rectifier voltage, rectifier current and load voltage only.
% IMPORTANT: a sampled local maximum is NOT proof of a global hardware MPP.
clc; rng(1622,'twister');
root=fileparts(mfilename('fullpath')); srcName='WECS_S7_Dynamic_Wind_PMSG';
source=fullfile(root,[srcName '.slx']);
assert(isfile(source),'Put this script beside %s',source);
assert(exist('fitnet','file')==2,'fitnet / Deep Learning Toolbox required');
res=fullfile(root,'stage16_results');if ~isfolder(res),mkdir(res);end
fid=fopen(fullfile(res,'stage16_report.txt'),'w');assert(fid>0,'Cannot write report');
cleaner=onCleanup(@() fclose(fid)); %#ok<NASGU>
log('STAGE 16 | Independent physical labels + sensorless neural MPPT');
log('Source unchanged: %s',source);
log('Hypothetical machine flux=0.075 Wb; averaged-switch model only.');
load_system(source);
assert(contains(lower(char(string(get_param([srcName '/Boost Converter'],'device_type')))),'averaged'), ...
    'Set source Boost Converter to Averaged Switch first.');
R=str2double(get_param([srcName '/DC Load Resistor'],'R'));
assert(isfinite(R)&&R>0,'Load mask R could not be read.');
flux=0.075; Ts=0.25; d0=0.68; dmin=0.60; dmax=0.76;
Ilimit=12; Vlimit=120; Wlimit=155;
trainWind=[6.60 6.80 7.00 7.20 7.35 7.50];
testWind=[6.90 7.30];
duties=[0.66 0.69 0.70 0.72 0.74 0.76];
Tstop=20; windowStart=15;
% First: one independent power-curve fit and one observation at the same
% fixed probe duty, per training wind. No wind reading goes into ANN.
rows=cell(0,13); trainX=[];trainY=[]; labelRows=cell(0,6);
for wi=1:numel(trainWind)
    v=trainWind(wi); log('\nTRAIN WIND %.2f m/s',v);
    pp=nan(size(duties)); status=false(size(duties));
    for di=1:numel(duties)
        d=duties(di);
        try
            so=steadySim(srcName,v,d,Tstop,flux);
            a=extract(so,R);
            k=a.t>=windowStart;
            assert(nnz(k)>10,'Insufficient settled-window samples');
            pout=meanTime(a.t(k),a.pout(k));
            pin=meanTime(a.t(k),a.vrect(k).*a.iin(k));
            w=meanTime(a.t(k),a.omega(k));
            early=find(k,1,'first'); late=find(k,1,'last');
            nd=max(3,round((late-early+1)/4));
            drift=abs(mean(a.pout(late-nd+1:late))-mean(a.pout(early:early+nd-1)))/max(1,pout);
            Ipk=max(abs(a.iin));Vpk=max([abs(a.vrect);abs(a.vout)]);
            good=all(isfinite([a.vrect;a.vout;a.iin;a.omega;a.cp])) && ...
                pout>0 && pin>0 && pout<=1.02*pin && Ipk<Ilimit && Vpk<Vlimit && ...
                min(a.omega)>=-0.01 && max(a.omega)<Wlimit && ...
                min(a.cp)>-0.001 && max(a.cp)<=0.431 && drift<0.04;
            rows(end+1,:)={v,d,pout,pin,w,Ipk,Vpk,drift,good, ...
                meanTime(a.t(k),a.vrect(k)),meanTime(a.t(k),a.iin(k)), ...
                meanTime(a.t(k),a.vout(k)), 'OK'}; %#ok<AGROW>
            if good,pp(di)=pout;status(di)=true;end
            log(' D %.3f: P %.3fW / Pin %.3fW, omega %.2f, Ipk %.2f [%s]',d,pout,pin,w,passfail(good));
        catch ME
            rows(end+1,:)={v,d,nan,nan,nan,nan,nan,nan,false,nan,nan,nan,ME.message}; %#ok<AGROW>
            log(' D %.3f: FAILURE: %s',d,ME.message);
        end
    end
    valid=find(status);
    if isempty(valid),log('No valid duty samples. ABORT.');writeScan();return;end
    [pbest,k]=max(pp(valid));idx=valid(k);
    isInterior=idx>1 && idx<numel(duties) && status(idx-1) && status(idx+1) && ...
        pbest>pp(idx-1) && pbest>pp(idx+1);
    separation=min(pbest-pp(max(1,idx-1)),pbest-pp(min(numel(duties),idx+1)));
    labelRows(end+1,:)={v,duties(idx),pbest,isInterior,separation,numel(valid)}; %#ok<AGROW>
    log(' Local sampled best D=%.3f, P=%.2fW; INTERIOR=%d, neighbor-margin=%.3fW', ...
        duties(idx),pbest,isInterior,separation);
    % Sensorless features must be measured at identical D=0.68 probe point;
    % probe run gives the model an identifiable electrical operating condition.
    if isInterior
        try
            o=steadySim(srcName,v,d0,Tstop,flux); a=extract(o,R);j=a.t>=windowStart;
            xx=[meanTime(a.t(j),a.vrect(j));meanTime(a.t(j),a.iin(j));meanTime(a.t(j),a.vout(j))];
            trainX(:,end+1)=xx;trainY(:,end+1)=duties(idx); %#ok<AGROW>
        catch ME
            log(' Probe measurement FAILED: %s',ME.message);
        end
    end
end
writeScan();
lab=cell2table(labelRows,'VariableNames',{'Wind_mps','DutyBest','PoutBest_W','Interior','NeighborMargin_W','ValidCount'});
writetable(lab,fullfile(res,'sampled_mpp_labels.csv'));
% Do NOT train if candidate peaks are absent. This is an explicit scientific gate.
if height(lab)<numel(trainWind) || ~all(lab.Interior) || size(trainX,2)~=numel(trainWind)
    log('\nGATE FAILED: insufficient distinct, interior, independently observed targets.');
    log('No ANN generated; inspect sampled curves/peak stability. Existing models untouched.');
    return;
end
log('\nAll %d training profiles have sampled interior maxima.',height(lab));
if range(lab.DutyBest)<0.009
    log('WARNING: near-constant duty labels: ANN adaptivity is not established by this dataset.');
end
% Small neural network with trainbr; report leave-one-out rather than only fit error.
mu=mean(trainX,2); sd=std(trainX,0,2);sd(sd<1e-8)=1;
X=(trainX-mu)./sd;
net=fitnet([4],'trainbr');
net.divideFcn='dividetrain'; net.inputs{1}.processFcns={};
net.outputs{2}.processFcns={}; net.trainParam.showWindow=false;
net.trainParam.epochs=300;
net=configure(net,X,trainY);net=train(net,X,trainY);
fitMAE=mean(abs(net(X)-trainY));
looe=nan(1,size(X,2));
for j=1:size(X,2)
    kk=setdiff(1:size(X,2),j);
    try
        nx=fitnet([4],'trainbr');nx.divideFcn='dividetrain';
        nx.inputs{1}.processFcns={};nx.outputs{2}.processFcns={};
        nx.trainParam.showWindow=false;nx.trainParam.epochs=200;
        nx=configure(nx,X(:,kk),trainY(:,kk));nx=train(nx,X(:,kk),trainY(:,kk));
        looe(j)=abs(nx(X(:,j))-trainY(j));
    catch ME,log('LOO fit %d failed: %s',j,ME.message);end
end
log('ANN train MAE=%.5f duty, leave-one-wind-out MAE=%.5f duty',fitMAE,mean(looe,'omitnan'));
save(fullfile(res,'physical_sensorless_ann.mat'),'net','mu','sd','trainX','trainY','lab','flux','d0');
writetable(table(trainWind(:),trainX(1,:)',trainX(2,:)',trainX(3,:)',trainY(:), ...
    'VariableNames',{'Wind_for_training_only','Vrect_probe_V','Irect_probe_A','Vout_probe_V','TargetDuty'}), ...
    fullfile(res,'ann_training_features.csv'));
% The neural controller has a common 10-s fixed-duty probe period.
% P&O and neural startup duty/phase are matched; fixed-duty .72 serves as
% strong reference, not a strawman fixed .60.
ctrl={'Fixed072','PO','ANN'};
mdlNames={'WECS_S16_Fixed072','WECS_S16_PO','WECS_S16_ANN'};
models=cell(size(ctrl));
for k=1:numel(ctrl)
    models{k}=clone(srcName,mdlNames{k});
    if k==1
        set_param([models{k} '/Averaged Duty Command'],'Value','0.72');
    else
        addControl(models{k},ctrl{k},net,mu,sd);
    end
    save_system(models{k});
    set_param(models{k},'SimulationCommand','update');
end
% Test on winds that were NOT in the label/training set. Fixed probe length
% =10s, 18-s evaluation leaves 8s for control; use same baseline period.
results=cell(0,10);
for wi=1:numel(testWind)
    v=testWind(wi);log('\nHELD-OUT CONSTANT WIND %.2f m/s',v);
    for k=1:numel(ctrl)
        try
            ss=steadySim(models{k},v,nan,22,flux);
            a=extract(ss,R);
            idx=a.t>=10;
            E=trapz(a.t(idx),a.pout(idx));
            pavg=meanTime(a.t(a.t>=17),a.pout(a.t>=17));
            Ipk=max(abs(a.iin));Vpk=max(abs(a.vout));
            safe=all(isfinite([a.vrect;a.vout;a.iin;a.omega])) && ...
                Ipk<Ilimit&&Vpk<Vlimit&&max(a.omega)<Wlimit&&min(a.omega)>=-0.01;
            % Duty timeseries from applied-delay log on adaptive models.
            if strcmp(ctrl{k},'Fixed072')
                applied=0.72+zeros(size(a.t));
            else
                applied=interpAligned(ss,'s16_duty',a.t,'previous');
            end
            results(end+1,:)={v,ctrl{k},E,pavg,Ipk,Vpk, ...
                min(applied),max(applied),safe,'OK'}; %#ok<AGROW>
            writematrix([a.t,a.vrect,a.iin,a.vout,a.omega,a.cp,applied,a.pout], ...
                fullfile(res,sprintf('heldout_%.2f_%s.csv',v,ctrl{k})));
            log(' %-8s E(10..22s)=%.2f J; P(17..22s)=%.2f W, Ipk=%.2f A duty %.3f..%.3f [%s]', ...
                ctrl{k},E,pavg,Ipk,min(applied),max(applied),passfail(safe));
        catch ME
            results(end+1,:)={v,ctrl{k},nan,nan,nan,nan,nan,nan,false,ME.message}; %#ok<AGROW>
            log(' %-8s FAILED: %s',ctrl{k},ME.message);
        end
    end
end
RT=cell2table(results,'VariableNames',{'Wind_mps','Controller','Energy_10to22_J', ...
    'SettledPout_W','PeakI_A','PeakV_V','MinDuty','MaxDuty','ScreenPass','Status'});
writetable(RT,fullfile(res,'heldout_controller_metrics.csv'));
log('\nInterpretation: higher energy alone is not a hardware efficiency or global-MPP proof.');
log('All results use hypothetical flux 0.075 Wb, averaged-switch converter, and provisional electrical screens.');
log('P&O and ANN have identical 10-s startup probes at duty 0.68; fixed 0.72 is a strong reference.');
try
    f=figure('Visible','off','Color','w');tiledlayout(1,2);
    for j=1:numel(testWind)
        nexttile;q=RT(RT.Wind_mps==testWind(j),:);
        bar(categorical(q.Controller,ctrl),q.Energy_10to22_J);grid on;
        title(sprintf('Held-out %.2f m/s',testWind(j)));ylabel('Delivered load energy, 10–22 s (J)');
    end
    exportgraphics(f,fullfile(res,'heldout_controller_comparison.png'),'Resolution',180);close(f);
catch ME,log('Plot failure: %s',ME.message);end
log('RESULTS COMPLETE: %s',res);

    function writeScan()
        TN={'Wind_mps','Duty','Pout_W','Pin_W','Omega_radps','PeakI_A','PeakV_V', ...
            'PowerDrift','ScreenPass','Vrect_V','Irect_A','Vout_V','Status'};
        if ~isempty(rows)
            tab=cell2table(rows,'VariableNames',TN);
            writetable(tab,fullfile(res,'physical_power_sweep.csv'));
        end
    end
    function o=steadySim(m,wind,d,stop,fluxWb)
        wt=timeseries([wind;wind],[0;stop]);wt=setinterpmethod(wt,'zoh');
        si=Simulink.SimulationInput(m);si=si.setVariable('s7_wind_profile',wt);
        si=si.setBlockParameter([m '/PMSG Machine'],'pm_flux_linkage',num2str(fluxWb,17));
        if isfinite(d)
            si=si.setBlockParameter([m '/Averaged Duty Command'],'Value',num2str(d,17));
        end
        si=si.setModelParameter('StopTime',num2str(stop), ...
            'ReturnWorkspaceOutputs','on','AlgebraicLoopMsg','error');
        o=sim(si);
    end
    function s=extract(o,loadR)
        [s.t,s.vout]=getSeries(o,'s6_vout');
        s.vrect=interpAligned(o,'s6_vrect',s.t,'linear');
        s.iin=interpAligned(o,'s6c_iin',s.t,'linear');
        s.omega=interpAligned(o,'s7_omega',s.t,'linear');
        s.cp=interpAligned(o,'s7_cp',s.t,'linear');
        s.pout=s.vout.^2/loadR;
    end
    function name=clone(old,new)
        target=fullfile(root,[new '.slx']);
        if bdIsLoaded(new),close_system(new,0);end
        if isfile(target),delete(target);end
        [ok,msg]=copyfile(source,target);assert(ok,'Copy source failed: %s',msg);
        load_system(target);name=new;
    end
    function addControl(m,kind,nnet,meanX,stdX)
        old=[m '/Averaged Duty Command'];h=get_param(old,'PortHandles');
        line=get_param(h.Outport(1),'Line');if line~=-1,delete_line(line);end
        delete_block(old);
        add_block('simulink/Math Operations/Product',[m '/Measured DC Power'], ...
            'Position',[1115 570 1160 610]);
        add_line(m,'Rectifier Voltage Converter/1','Measured DC Power/1','autorouting','on');
        add_line(m,'Input Current PS Converter/1','Measured DC Power/2','autorouting','on');
        inputSrc={'Measured DC Power','Rectifier Voltage Converter','Input Current PS Converter','Load Voltage Converter'};
        inNames={'Power','Vrect','Iin','Vout'};
        for ii=1:4
            add_block('simulink/Discrete/Zero-Order Hold',[m '/Sample ' inNames{ii}], ...
                'SampleTime',num2str(Ts),'Position',[1170 460+45*ii 1220 480+45*ii]);
            add_line(m,[inputSrc{ii} '/1'],['Sample ' inNames{ii} '/1'],'autorouting','on');
        end
        add_block('simulink/Sources/Digital Clock',[m '/MPPT Sample Clock'], ...
            'SampleTime',num2str(Ts),'Position',[1160 760 1210 795]);
        ctrlpath=[m '/MPPT Controller'];
        add_block('simulink/User-Defined Functions/MATLAB Function',ctrlpath, ...
            'Position',[1270 580 1450 710]);
        sf=sfroot;ch=sf.find('-isa','Stateflow.EMChart','Path',ctrlpath);
        assert(~isempty(ch),'Cannot find MATLAB Function chart');
        if strcmp(kind,'PO'),ch.Script=poCode();else,ch.Script=annCode(nnet,meanX,stdX);end
        for ii=1:4
            add_line(m,['Sample ' inNames{ii} '/1'],sprintf('MPPT Controller/%d',ii),'autorouting','on');
        end
        add_line(m,'MPPT Sample Clock/1','MPPT Controller/5','autorouting','on');
        add_block('simulink/Discrete/Unit Delay',[m '/Applied Duty Delay'], ...
            'SampleTime',num2str(Ts),'InitialCondition',num2str(d0), ...
            'Position',[1470 645 1525 685]);
        add_line(m,'MPPT Controller/1','Applied Duty Delay/1','autorouting','on');
        add_line(m,'Applied Duty Delay/1','Gate Physical Converter/1','autorouting','on');
        add_block('simulink/Sinks/To Workspace',[m '/Applied Duty Log'], ...
            'VariableName','s16_duty','SaveFormat','Timeseries', ...
            'Position',[1500 570 1630 600]);
        add_line(m,'Applied Duty Delay/1','Applied Duty Log/1','autorouting','on');
    end
    function code=poCode()
        L={
         'function d=controller(P,V,I,Vo,t)'
         '%#codegen'
         'persistent duty oldP dir lastT'
         'if isempty(duty), duty=0.68;oldP=P;dir=1;lastT=-1;end'
         'if t>=lastT+0.125'
         ' if t>=10.0'
         '   if P<oldP-0.2, dir=-dir; end'
         '   duty=min(0.76,max(0.60,duty+0.005*dir));'
         ' end'
         ' oldP=P;lastT=t;'
         'end'
         'd=duty;'
         'end'};
        code=strjoin(L,newline);
    end
    function code=annCode(nn,mux,sx)
        % Standard fitnet one-hidden-layer with tansig, purelin output.
        % MATLAB neural-network preprocessing functions disabled in training.
        W1=mat2str(nn.IW{1,1},16);b1=mat2str(nn.b{1},16);
        W2=mat2str(nn.LW{2,1},16);b2=mat2str(nn.b{2},16);
        L={
         'function d=controller(P,V,I,Vo,t)'
         '%#codegen'
         'persistent duty oldTick'
         'if isempty(duty), duty=0.68;oldTick=-1;end'
         'if t>=oldTick+0.125'
         ' if t>=10.0'
         '   x=[V;I;Vo];'
         ['   x=(x-' mat2str(mux,16) ')./' mat2str(sx,16) ';']
         ['   h=tanh(' W1 '*x+' b1 ');']
         ['   target=' W2 '*h+' b2 ';']
         '   target=min(0.76,max(0.60,target));'
         '   duty=duty+min(0.005,max(-0.005,target-duty));'
         ' end'
         ' oldTick=t;'
         'end'
         'd=duty;'
         'end'};
        code=strjoin(L,newline);
    end
    function log(fmt,varargin)
        msg=sprintf(fmt,varargin{:});fprintf('%s\n',msg);fprintf(fid,'%s\n',msg);
    end
end
function [t,x]=getSeries(o,name)
q=o.get(name);assert(isa(q,'timeseries'),'Missing timeseries: %s',name);
t=double(q.Time(:));x=double(q.Data(:));
assert(numel(t)==numel(x),'Bad scalar timeseries %s',name);
end
function y=interpAligned(o,name,t,method)
[tt,x]=getSeries(o,name);[tt,ix]=unique(tt,'last');x=x(ix);
y=interp1(tt,x,t,method,'extrap');
end
function y=meanTime(t,x)
t=t(:);x=x(:);y=trapz(t,x)/max(eps,t(end)-t(1));
end
function a=passfail(x)
if x,a='PASS';else,a='SCREEN_FAIL';end
end
