function view_model
% Open the arranged, full AI MPPT model for visual inspection.
root=fileparts(mfilename('fullpath'));
f=fullfile(root,'Models','WECS_S16_ANN_PRESENTATION.slx');
assert(isfile(f),'Missing presentation Simulink model');
load_system(f);open_system('WECS_S16_ANN_PRESENTATION');
end
